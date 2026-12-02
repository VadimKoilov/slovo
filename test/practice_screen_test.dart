// Виджет-тесты тренировки: защита от двойного тапа по кнопкам ответа.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:slovo/main.dart';
import 'package:slovo/services/settings.dart';
import 'package:slovo/services/word_store.dart';
import 'package:slovo/widgets/note_block.dart';

import 'font_setup.dart';

void main() {
  setupTestFonts();

  testWidgets('двойной тап «Знаю» отмечает слово ровно один раз', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'engine_mode': 'local'});
    final store = WordStore(await SharedPreferences.getInstance());
    await store.load();
    await store.add('a one', 'первое');
    await store.add('b two', 'второе');
    await store.add('c three', 'третье');

    // Широкое окно, как в golden_test: навигация слева, вкладки в IndexedStack.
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

    await tester.tap(find.text('Тренировка'));
    await tester.pumpAndSettle();

    // Переворачиваем карточку — появляются кнопки ответа.
    await tester.tap(find.byType(NoteBlock).last);
    await tester.pumpAndSettle(const Duration(seconds: 1));

    // Двойной тап до перестройки дерева: оба попадают по той же кнопке.
    await tester.tap(find.text('Знаю'), warnIfMissed: false);
    await tester.tap(find.text('Знаю'), warnIfMissed: false);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(
      store.learned.length,
      1,
      reason:
          'слово должно быть отмечено выученным ровно один раз, '
          'а не переключено обратно вторым тапом',
    );
    expect(
      find.text('2 из 3'),
      findsOneWidget,
      reason: 'прогресс должен сдвинуться на одну карточку, а не на две',
    );
  });
}
