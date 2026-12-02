// Виджет-тесты экрана переводчика: гонка движков и сохранение пары.
// Сеть и локальный канал подменяются управляемыми Completer'ами.
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:slovo/main.dart';
import 'package:slovo/services/settings.dart';
import 'package:slovo/services/translator.dart';
import 'package:slovo/services/word_store.dart';

import 'font_setup.dart';

late Completer<Object?> _localReply;

void mockLocalEngine() {
  const channel = MethodChannel('dev.slovo/local_translate');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async => _localReply.future);
}

Future<WordStore> emptyStore() async {
  SharedPreferences.setMockInitialValues({'engine_mode': 'local'});
  final store = WordStore(await SharedPreferences.getInstance());
  await store.load();
  return store;
}

void main() {
  setupTestFonts();

  setUp(() {
    _localReply = Completer<Object?>();
    mockLocalEngine();
    addTearDown(() {
      TranslatorService.clientOverride = null;
      const channel = MethodChannel('dev.slovo/local_translate');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  });

  Future<void> pumpTranslator(WidgetTester tester, WordStore store) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      SlovoApp(
        store: store,
        settings: Settings(prefs),
        practiceRng: Random(42),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
  }

  testWidgets(
    'поздний ответ локального движка не перебивает свежий онлайн-ответ',
    (tester) async {
      final store = await emptyStore();
      final onlineReply = Completer<http.Response>();
      TranslatorService.clientOverride = MockClient((request) async {
        return onlineReply.future;
      });

      await pumpTranslator(tester, store);

      // Локальный запрос ушёл и висит (канал не отвечает).
      await tester.enterText(find.byType(TextField).first, 'hello');
      await tester.pump(const Duration(milliseconds: 600));

      // Переключаемся на онлайн — уходит второй запрос.
      await tester.tap(find.text('онлайн'));
      await tester.pump(const Duration(milliseconds: 600));

      // Онлайн отвечает первым.
      onlineReply.complete(
        http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'sentences': [
                {'trans': 'привет онлайн', 'orig': 'hello'},
              ],
              'dict': [],
              'src': 'en',
            }),
          ),
          200,
        ),
      );
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text('привет онлайн'), findsOneWidget);

      // Локальный ответ приезжает позже — должен быть отброшен как устаревший.
      // runAsync: ответ канала резолвится в реальной зоне биндинга, без этого
      // он может доехать только к разборке дерева (mounted=false).
      await tester.runAsync(() async {
        _localReply.complete('привет локально');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(
        find.text('привет локально'),
        findsNothing,
        reason: 'устаревший ответ чужого режима не должен попасть на экран',
      );
      expect(find.text('привет онлайн'), findsOneWidget);
    },
  );

  testWidgets('«Сохранить» в окне дебаунса хранит пару того, что показано', (
    tester,
  ) async {
    final store = await emptyStore();

    await pumpTranslator(tester, store);

    // Начальный перевод отвечает локальный движок (режим по умолчанию).
    await tester.enterText(find.byType(TextField).first, 'let you in');
    await tester.runAsync(() async {
      _localReply.complete('впустить');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('впустить'), findsOneWidget);

    // Правка ещё не «отпущена» дебаунсу — на экране прежний перевод.
    await tester.enterText(find.byType(TextField).first, 'let you i');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('впустить'), findsOneWidget);

    // Сохраняем ровно в этом окне.
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(
      store.contains('let you in', 'впустить'),
      isTrue,
      reason: 'пара должна совпадать с показанным переводом',
    );
    expect(
      store.contains('let you i', 'впустить'),
      isFalse,
      reason: 'свежая правка ввода не должна склеиваться со старым ответом',
    );

    // Досыпаем висящий дебаунс, чтобы тест не кончился с незакрытым таймером.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle(const Duration(seconds: 2));
  });

  testWidgets('поздний локальный ответ после смены направления отбрасывается', (
    tester,
  ) async {
    final store = await emptyStore();
    // Очередь ответов канала: у каждого запроса свой Completer.
    final replies = <Completer<Object?>>[];
    const channel = MethodChannel('dev.slovo/local_translate');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final completer = Completer<Object?>();
          replies.add(completer);
          return completer.future;
        });

    await pumpTranslator(tester, store);

    // Запрос A ушёл (en→ru) и висит.
    await tester.enterText(find.byType(TextField).first, 'hello');
    await tester.pump(const Duration(milliseconds: 600));

    // Смена направления — запрос B (ru→en).
    await tester.tap(find.byTooltip('Поменять направление перевода'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(replies.length, 2);

    // A отвечает переводом для старого направления — на экран не попадёт.
    // pump, а не pumpAndSettle: пока B в полёте, спиннер крутится вечно.
    await tester.runAsync(() async {
      replies[0].complete('привет по-старому');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('привет по-старому'),
      findsNothing,
      reason: 'ответ старого направления не должен попасть на экран',
    );
    expect(find.text('Переводим…'), findsOneWidget);

    // B отвечает свежим переводом — теперь показываем. Строку берём
    // отличную от ввода, чтобы не путаться с текстом поля при поиске.
    await tester.runAsync(() async {
      replies[1].complete('hey');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('hey'), findsOneWidget);
  });

  testWidgets('ошибка старого запроса не всплывает после смены направления', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'engine_mode': 'online'});
    final store = WordStore(await SharedPreferences.getInstance());
    await store.load();
    final replies = <Completer<http.Response>>[];
    TranslatorService.clientOverride = MockClient((request) async {
      final completer = Completer<http.Response>();
      replies.add(completer);
      return completer.future;
    });

    await pumpTranslator(tester, store);

    // Запрос A ушёл (en→ru) и висит.
    await tester.enterText(find.byType(TextField).first, 'hello');
    await tester.pump(const Duration(milliseconds: 600));

    // Смена направления — запрос B (ru→en) в полёте.
    await tester.tap(find.byTooltip('Поменять направление перевода'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(replies.length, 2);

    // A падает — его ошибка уже не про то, что на экране.
    replies[0].complete(http.Response('boom', 500));
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('Не удалось связаться с переводчиком'),
      findsNothing,
      reason: 'ошибка устаревшего запроса не должна показываться',
    );
    expect(find.text('Переводим…'), findsOneWidget);

    // B отвечает — нормальный результат.
    replies[1].complete(
      http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'sentences': [
              {'trans': 'привет', 'orig': 'hello'},
            ],
            'dict': [],
            'src': 'ru',
          }),
        ),
        200,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('привет'), findsOneWidget);
  });

  testWidgets('своя правка применяется и уходит в словарь', (tester) async {
    final store = await emptyStore();
    await pumpTranslator(tester, store);

    await tester.enterText(find.byType(TextField).first, 'let you in');
    await tester.runAsync(() async {
      _localReply.complete('впустить');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('впустить'), findsOneWidget);

    // Вход в правку: второй TextField предзаполнен переводом, «Сохранить» скрыта.
    await tester.tap(find.byTooltip('Свой перевод'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    final editField = find.byType(TextField).at(1);
    expect(
      tester.widget<TextField>(editField).controller!.text,
      'впустить',
      reason: 'поле правки предзаполняется показанным переводом',
    );
    expect(find.text('Сохранить'), findsNothing);

    // Свой вариант, «Готово» — на экране правка вместо машинного текста.
    await tester.enterText(editField, 'впустить и обрадоваться');
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('впустить и обрадоваться'), findsOneWidget);
    expect(find.text('впустить'), findsNothing);

    // Повторный вход — поле с применённой правкой; отмена возвращает её же.
    await tester.tap(find.byTooltip('Свой перевод'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
      'впустить и обрадоваться',
    );
    await tester.tap(find.byTooltip('Отменить правку'));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // В словарь уходит ровно то, что показано.
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(store.contains('let you in', 'впустить и обрадоваться'), isTrue);
    expect(store.contains('let you in', 'впустить'), isFalse);
  });

  testWidgets('пустая правка — отмена, в словарь уходит машинный перевод', (
    tester,
  ) async {
    final store = await emptyStore();
    await pumpTranslator(tester, store);

    await tester.enterText(find.byType(TextField).first, 'let you in');
    await tester.runAsync(() async {
      _localReply.complete('впустить');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle(const Duration(seconds: 2));

    await tester.tap(find.byTooltip('Свой перевод'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await tester.enterText(find.byType(TextField).at(1), '   ');
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.text('впустить'), findsOneWidget);
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(store.contains('let you in', 'впустить'), isTrue);
  });

  testWidgets(
    'новый ввод закрывает правку и сбрасывает её к свежему переводу',
    (tester) async {
      final store = await emptyStore();
      // Очередь ответов: у каждого запроса свой Completer.
      final replies = <Completer<Object?>>[];
      const channel = MethodChannel('dev.slovo/local_translate');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            final completer = Completer<Object?>();
            replies.add(completer);
            return completer.future;
          });

      await pumpTranslator(tester, store);

      await tester.enterText(find.byType(TextField).first, 'let you in');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.runAsync(() async {
        replies[0].complete('впустить');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle(const Duration(seconds: 2));

      await tester.tap(find.byTooltip('Свой перевод'));
      await tester.pumpAndSettle(const Duration(seconds: 2));
      expect(find.text('Готово'), findsOneWidget);

      // Новый ввод во время правки: правка гаснет, приходит свежий перевод.
      await tester.enterText(find.byType(TextField).first, 'goodbye');
      await tester.pump(const Duration(milliseconds: 600));
      await tester.runAsync(() async {
        replies[1].complete('до свидания');
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle(const Duration(seconds: 2));

      expect(find.text('Готово'), findsNothing);
      expect(find.text('до свидания'), findsOneWidget);
      expect(
        store.contains('let you in', 'до свидания'),
        isFalse,
        reason: 'правка не должна склеиться с новым переводом',
      );
    },
  );
}
