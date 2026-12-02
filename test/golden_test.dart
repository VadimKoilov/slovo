// Скриншоты-«золотые» файлы для визуальной проверки интерфейса.
// Запуск: flutter test --update-goldens test/golden_test.dart
//
// Переводчик подменён MockClient — сеть в тестах недоступна.
import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:slovo/main.dart';
import 'package:slovo/services/settings.dart';
import 'package:slovo/services/translator.dart';
import 'package:slovo/services/word_store.dart';
import 'package:slovo/widgets/note_block.dart';

import 'font_setup.dart';

void mockTranslator() {
  TranslatorService.clientOverride = MockClient((request) async {
    final q = request.url.queryParameters['q'] ?? '';
    // Кириллица в теле — только через utf8-байты.
    return http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'sentences': [
            {'trans': 'впустить', 'orig': q},
          ],
          'dict': [
            {
              'pos': 'verb',
              'terms': ['впускать', 'разрешить войти'],
            },
            {
              'pos': 'phrase',
              'terms': ['дать войти', 'пустить внутрь'],
            },
          ],
          'src': 'en',
        }),
      ),
      200,
    );
  });
}

Future<WordStore> seededStore({bool empty = false}) async {
  // Онлайн-режим: в тестах нет платформенной реализации локального перевода.
  SharedPreferences.setMockInitialValues({'engine_mode': 'online'});
  final store = WordStore(await SharedPreferences.getInstance());
  await store.load();
  if (empty) return store;
  await store.add('let you in', 'впустить');
  await store.add('the sooner the better', 'чем скорее, тем лучше');
  await store.add('perseverance', 'упорство');
  final p = store.words.firstWhere((w) => w.en == 'perseverance');
  store.toggleLearned(p.id);
  return store;
}

void main() {
  // В тестах шрифты из сети не грузим: золотые файлы должны быть
  // детерминированными на любой машине.
  setupTestFonts();

  testWidgets('переводчик на узком телефоне: без переполнений', (tester) async {
    mockTranslator();
    final store = await seededStore();
    tester.view.devicePixelRatio = 2.75;
    tester.view.physicalSize = const Size(1080, 2340);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      SlovoApp(
        store: store,
        settings: Settings(prefs),
        practiceRng: Random(42),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));

    await tester.enterText(find.byType(TextField).first, 'let you in');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await expectLater(
      find.byType(SlovoApp),
      matchesGoldenFile('goldens/translate_phone.png'),
    );
  });

  testWidgets('тренировка подхватывает слова, сохранённые после запуска', (
    tester,
  ) async {
    mockTranslator();
    final store = await seededStore(empty: true);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      SlovoApp(
        store: store,
        settings: Settings(prefs),
        practiceRng: Random(42),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));

    // Пустой словарь — приглашение сохранить слова.
    await tester.tap(find.text('Тренировка'));
    await tester.pumpAndSettle();
    expect(find.text('Сначала сохраните слова'), findsOneWidget);

    // Слово добавили, когда тренировка уже построена (IndexedStack).
    await store.add('perseverance', 'настойчивость');
    await tester.pumpAndSettle();

    // Колода пересобралась: карточка видна, а не «Всё выучено».
    expect(find.text('Всё выучено — зачёт!'), findsNothing);
    expect(
      find.text('perseverance').evaluate().isNotEmpty ||
          find.text('настойчивость').evaluate().isNotEmpty,
      isTrue,
      reason: 'на карточке должна быть одна из сторон слова',
    );
  });

  testWidgets('экраны приложения', (tester) async {
    mockTranslator();
    final store = await seededStore();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      SlovoApp(
        store: store,
        settings: Settings(prefs),
        practiceRng: Random(42),
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await expectLater(
      find.byType(SlovoApp),
      matchesGoldenFile('goldens/translate_empty.png'),
    );

    await tester.enterText(find.byType(TextField).first, 'let you in');
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle(const Duration(seconds: 4));
    await expectLater(
      find.byType(SlovoApp),
      matchesGoldenFile('goldens/translate_result.png'),
    );

    await tester.tap(find.text('Слова'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SlovoApp),
      matchesGoldenFile('goldens/words.png'),
    );

    await tester.tap(find.text('Тренировка'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(SlovoApp),
      matchesGoldenFile('goldens/practice_front.png'),
    );

    await tester.tap(find.byType(NoteBlock).last);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    await expectLater(
      find.byType(SlovoApp),
      matchesGoldenFile('goldens/practice_back.png'),
    );
  });
}
