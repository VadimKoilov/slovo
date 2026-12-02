// Модульные тесты хранилища слов и парсера переводчика.
// Запуск: flutter test test/unit_tests.dart
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:slovo/models/saved_word.dart';
import 'package:slovo/services/local_engine.dart';
import 'package:slovo/services/settings.dart';
import 'package:slovo/services/translator.dart';
import 'package:slovo/services/word_store.dart';

Future<WordStore> storeWith(Map<String, Object> initial) async {
  SharedPreferences.setMockInitialValues(initial);
  final store = WordStore(await SharedPreferences.getInstance());
  await store.load();
  return store;
}

/// Хранилище с «переполненным диском»: чтение работает, любая запись падает.
class _BrokenDiskPrefs implements SharedPreferences {
  _BrokenDiskPrefs([this._savedWords]);

  final String? _savedWords;

  @override
  String? getString(String key) => key == 'saved_words' ? _savedWords : null;

  @override
  Future<bool> setString(String key, String value) async {
    throw Exception('диск переполнен');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  test('добавление, дедупликация и порядок (новые сверху)', () async {
    final store = await storeWith({});
    expect(await store.add('let you in', 'впустить'), isTrue);
    expect(await store.add('perseverance', 'упорство'), isTrue);
    expect(await store.add('Let You In', 'Впустить'), isFalse); // дубликат
    expect(store.words.length, 2);
    expect(store.words.first.en, 'perseverance');
    expect(store.contains('let you in', 'впустить'), isTrue);
  });

  test('сохранение и повторная загрузка (roundtrip)', () async {
    final store = await storeWith({});
    await store.add('let you in', 'впустить');
    final id = store.words.single.id;

    // Новый инстанс поверх тех же mock-значений видит сохранённое.
    SharedPreferences.setMockInitialValues({
      'saved_words': jsonEncode(store.words.map((w) => w.toJson()).toList()),
    });
    final restored = WordStore(await SharedPreferences.getInstance());
    await restored.load();
    expect(restored.words.length, 1);
    expect(restored.words.single.id, id);
    expect(restored.toLearn.length, 1);

    await restored.toggleLearned(id);
    expect(restored.learned.length, 1);
    expect(restored.toLearn, isEmpty);
  });

  test('одна повреждённая запись не стирает остальные', () async {
    final good = SavedWord(
      id: '1',
      en: 'let you in',
      ru: 'впустить',
      createdAt: 1000,
    ).toJson();
    final raw = jsonEncode([
      good,
      {'id': 2},
    ]); // нет en/ru → бросит при парсинге
    final store = await storeWith({'saved_words': raw});

    expect(store.words.length, 1, reason: 'хорошая запись должна остаться');
    expect(store.words.single.en, 'let you in');
    expect(
      await SharedPreferences.getInstance().then(
        (p) => p.getString('saved_words_corrupt'),
      ),
      raw,
      reason: 'сырые данные должны попасть в резервный ключ',
    );
  });

  test('целиком нечитаемый JSON: без падения, сырьё в резерве', () async {
    final store = await storeWith({'saved_words': 'не json{{'});
    expect(store.words, isEmpty);
    expect(
      await SharedPreferences.getInstance().then(
        (p) => p.getString('saved_words_corrupt'),
      ),
      'не json{{',
    );
  });

  test('load: переполненный диск не роняет запуск (битые записи)', () async {
    final good = SavedWord(
      id: '1',
      en: 'let you in',
      ru: 'впустить',
      createdAt: 1000,
    ).toJson();
    final raw = jsonEncode([
      good,
      {'id': 2},
    ]);
    final store = WordStore(_BrokenDiskPrefs(raw));

    await store.load();

    expect(
      store.words.single.en,
      'let you in',
      reason: 'распознанные слова остаются в памяти, сбой записи не мешает',
    );
  });

  test('load: переполненный диск не роняет запуск (нечитаемый JSON)', () async {
    final store = WordStore(_BrokenDiskPrefs('не json{{'));
    await store.load();
    expect(store.words, isEmpty);
  });

  test('удаление возвращает слово, restore ставит его на место', () async {
    final store = await storeWith({});
    await store.add('a one', 'первое');
    await store.add('b two', 'второе');
    final removed = await store.remove(store.words.first.id);
    expect(removed, isNotNull);
    expect(removed!.en, 'b two');
    expect(store.words.length, 1);

    await store.restore(removed);
    expect(store.words.length, 2);
    expect(store.words.first.en, 'b two', reason: 'порядок по createdAt');
    expect(await store.remove('нет такого'), isNull);
  });

  test('LocalEngine без платформенной реализации бросает исключение', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // В тестовом окружении нет ни ML Kit, ни macOS-канала.
    await expectLater(
      LocalEngine().translate('hello', from: 'en', to: 'ru'),
      throwsException,
    );
  });

  test('Settings: битый engine_mode откатывается на локальный', () async {
    SharedPreferences.setMockInitialValues({'engine_mode': 'сломано'});
    final settings = Settings(await SharedPreferences.getInstance());
    expect(
      settings.engineMode,
      'local',
      reason: 'некорректное значение не должно уводить в онлайн молча',
    );
  });

  test('Settings: корректные значения читаются как есть', () async {
    SharedPreferences.setMockInitialValues({'engine_mode': 'online'});
    final settings = Settings(await SharedPreferences.getInstance());
    expect(settings.engineMode, 'online');
  });

  test('Settings: сбой записи режима не роняет переключение', () async {
    final settings = Settings(_BrokenDiskPrefs());
    settings.engineMode = 'online';
    // Даём сбойной записи доехать: до фикса это падает как необработанная
    // асинхронная ошибка, а не молчит.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(
      settings.engineMode,
      'local',
      reason: 'запись не удалась — читается прежнее',
    );
  });

  test('hasForeignScript: чужая письменность в en⇄ru-переводе', () {
    // Реальный мусор системной нейросети macOS: «skating rink» → «зала溜жки».
    expect(LocalEngine.hasForeignScript('зала溜жки на коньках'), isTrue);
    expect(LocalEngine.hasForeignScript('こんにちは'), isTrue); // кана
    expect(LocalEngine.hasForeignScript('안녕하세요'), isTrue); // хангыль
    expect(LocalEngine.hasForeignScript('مرحبا'), isTrue); // арабица
    expect(LocalEngine.hasForeignScript('שלום'), isTrue); // иврит
    // Нормальные выводы: кириллица, латиница с диакритикой, типографика.
    expect(LocalEngine.hasForeignScript('каток'), isFalse);
    expect(LocalEngine.hasForeignScript('позвольте вам войти'), isFalse);
    expect(LocalEngine.hasForeignScript('café naïve — «привет», №5'), isFalse);
    expect(LocalEngine.hasForeignScript('hello — world… 123!'), isFalse);
    expect(LocalEngine.hasForeignScript(''), isFalse);
  });

  test(
    'LocalEngine: мусорная письменность в ответе считается ошибкой',
    () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('dev.slovo/local_translate');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => 'зала溜жки на коньках',
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      // Иероглиф в русском тексте — сбой модели, а не перевод: экран должен
      // показать карточку ошибки с «Повторить» и «Онлайн-режим».
      await expectLater(
        LocalEngine().translate('skating rink', from: 'en', to: 'ru'),
        throwsException,
      );
    },
  );

  test('LocalEngine: нормальный ответ проходит насквозь', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('dev.slovo/local_translate');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => 'каток');
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    expect(
      await LocalEngine().translate('skating rink', from: 'en', to: 'ru'),
      'каток',
    );
  });

  test('LocalEngine: пустой ответ канала считается ошибкой', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('dev.slovo/local_translate');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    // null от канала — не «пустой перевод», а сбой: экран должен показать
    // карточку ошибки, как это делает онлайн-парсер.
    await expectLater(
      LocalEngine().translate('hello', from: 'en', to: 'ru'),
      throwsException,
    );
  });

  test('looksRussian: кириллица, латиница, цифры', () {
    expect(TranslatorService.looksRussian('привет'), isTrue);
    expect(TranslatorService.looksRussian('hello'), isFalse);
    expect(TranslatorService.looksRussian('привет hello'), isTrue);
    // Кириллических букв больше, чем латинских, — побеждает русский.
    expect(TranslatorService.looksRussian('hello привет'), isTrue);
    expect(TranslatorService.looksRussian('123!'), isFalse);
  });

  test('парсер: словарь и фразы', () async {
    TranslatorService.clientOverride = MockClient((request) async {
      // Кириллица в теле: только через utf8-байты (String-конструктор
      // кодирует latin1 и бросает исключение).
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'sentences': [
              {'trans': 'настойчивость', 'orig': 'perseverance'},
            ],
            'dict': [
              {
                'pos': 'noun',
                'terms': ['настойчивость', 'упорство'],
              },
            ],
          }),
        ),
        200,
      );
    });
    final t = await TranslatorService.translate(
      'perseverance',
      from: 'en',
      to: 'ru',
    );
    expect(t.output, 'настойчивость');
    expect(t.dict.single.pos, 'noun');
    expect(TranslatorService.posLabel('noun'), 'сущ.');
    expect(TranslatorService.posLabel('unknown-pos'), 'unknown-pos');
  });

  test('парсер: пустой перевод и ошибка HTTP бросают исключение', () async {
    TranslatorService.clientOverride = MockClient((request) async {
      return http.Response(jsonEncode({'sentences': null, 'dict': null}), 200);
    });
    // Пустой перевод считается ошибкой — экран покажет карточку с «Повторить».
    expect(
      () => TranslatorService.translate('ok', from: 'en', to: 'ru'),
      throwsException,
    );
  });

  test(
    'парсер: пустой список предложений и HTTP 429 бросают исключение',
    () async {
      TranslatorService.clientOverride = MockClient((request) async {
        return http.Response(jsonEncode({'sentences': []}), 200);
      });
      expect(
        () => TranslatorService.translate('x', from: 'en', to: 'ru'),
        throwsException,
      );

      TranslatorService.clientOverride = MockClient((request) async {
        return http.Response('too many requests', 429);
      });
      expect(
        () => TranslatorService.translate('x', from: 'en', to: 'ru'),
        throwsException,
      );
    },
  );
}
