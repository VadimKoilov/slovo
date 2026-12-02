# Свой перевод: правка результата до сохранения — план реализации

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Карандаш ✎ в шапке блока результата переводчика: перевод правится на месте, «Готово» применяет правку — и в словарь уходит именно она.

**Architecture:** Правка живёт целиком в `_TranslateScreenState` и реиспользует существующий `_displayOverride` — тот же «что показываем», что и у словарных чипов. Сохранение (`_pair`), индикатор «Сохранено» и существующие сбросы override работают без изменений. Хранение `SavedWord`, `WordStore`, движки и направление не трогаются.

**Tech Stack:** Flutter/Dart, виджет-тесты с моком канала `dev.slovo/local_translate` (паттерн `translate_screen_test.dart`).

**Spec:** `docs/superpowers/specs/2026-12-02-custom-translation-edit-design.md`

## Global Constraints

- UI-текст и комментарии — по-русски, в стиле проекта (комментарии объясняют «почему»).
- Стиль — токены `Inks.*` / `Type.*`; цвет правки = цвет стороны перевода (`outputColor`: `penRed` для ru, `inkBlue` для en).
- Формат `SavedWord`, `WordStore`, `TranslatorService`, `LocalEngine`, определение направления — не менять.
- После каждой задачи: `flutter test` (весь набор зелёный), `flutter analyze` без замечаний, `dart format` каноничный.
- Коммиты в стиле репозитория — русские однострочники без conventional-commit префиксов.

## Review Focus

- Правка из одних пробелов после trim — это отмена, а не пустая строка в словарь (тест в задаче 2).
- Смена ввода/режима/направления во время правки закрывает её и сбрасывает override — правка не должна «прилипнуть» к новому переводу (тест в задаче 2; место фиксации — начало `_translate`).
- Повторный вход в правку после применения — поле предзаполнено применённым текстом (тест в задаче 1).
- Направление ru→en: правка и её поле — синие (`inkBlue`), а не красные; проверяется глазами при ручной проверке, в виджет-тесте не пиннится.

---

### Task 1: Режим правки — применить и сохранить

**Files:**
- Modify: `lib/screens/translate_screen.dart` (состояние `_TranslateScreenState`, строки ~29–46; блок результата `_outputBlock()`, строки ~370–440)
- Modify: `test/goldens/translate_result.png` (перегенерация — в шапке результата появилась кнопка)
- Test: `test/translate_screen_test.dart`

**Interfaces:**
- Consumes: существующие `_output` (getter), `_displayOverride`, `_pair`, `_isSaved`, паттерн теста `_localReply` / `pumpTranslator`.
- Produces: поля `_editing` (bool), `_editController` (TextEditingController); методы `_startEdit()`, `_applyEdit()`, `_cancelEdit()`; в UI — tooltip `Свой перевод` (карандаш), tooltip `Отменить правку` (крестик), кнопка `Готово`; поле правки — второй `TextField` на экране (`find.byType(TextField).at(1)`).

- [ ] **Step 1: Write the failing test**

В `test/translate_screen_test.dart` добавить виджет-тест (после существующих):

```dart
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/translate_screen_test.dart --plain-name 'своя правка применяется и уходит в словарь'`
Expected: FAIL — `find.byTooltip('Свой перевод')` не находится (кнопки нет).

- [ ] **Step 3: Implement edit mode in `_TranslateScreenState`**

Состояние (рядом с `_displayOverride`):
- `final _editController = TextEditingController();` (+ `dispose()` в `dispose()`), `bool _editing = false;`

Методы:
- `_startEdit()`: `_editController.text = _output; _editing = true;` (в одном `setState`).
- `_applyEdit()`: `_editing = false;` и, если `_editController.text.trim()` непуст, `_displayOverride = trim-текст`. Пустая правка в этой задаче ведёт как отмена (override не трогается) — пиннится в задаче 2.
- `_cancelEdit()`: только `_editing = false;`.

Блок результата `_outputBlock()` (ветка `t != null`, `!_loading`, `_error == null`):
- При `_editing`: в шапке `Text(label)` + `Spacer()` + `TextButton('Готово', onPressed: _applyEdit)` + `IconButton(Icons.close_rounded, tooltip: 'Отменить правку', onPressed: _cancelEdit)`; тело — `TextField(controller: _editController, autofocus: true, minLines: 2, maxLines: 6, cursorColor: outputColor, style: Type.translation.copyWith(color: outputColor))`, hint `Свой вариант…` (`Inks.muted` с прозрачностью, `Type.translation`); словарные чипы и «Сохранить» не рендерятся.
- Иначе: текущая раскладка + перед `FilledButton.icon` «Сохранить» — `IconButton(Icons.edit_rounded, tooltip: 'Свой перевод', onPressed: _startEdit, size: 18, color: Inks.muted)`.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/translate_screen_test.dart`
Expected: PASS (все тесты файла, включая новый).

- [ ] **Step 5: Regenerate goldens (появилась кнопка в шапке результата)**

Run: `flutter test --update-goldens test/golden_test.dart && flutter test`
Expected: золотые файлы обновлены, весь набор зелёный.

- [ ] **Step 6: Analyze + format + commit**

```bash
flutter analyze && dart format lib/screens/translate_screen.dart test/translate_screen_test.dart
git add lib/screens/translate_screen.dart test/translate_screen_test.dart test/goldens
git commit -m "Свой перевод: правка результата на месте до сохранения"
```

---

### Task 2: Хвостовые случаи — пустая правка и сброс при новом переводе

**Files:**
- Modify: `lib/screens/translate_screen.dart` (метод `_translate`, начальный `setState` ~строки 93–97)
- Modify: `README.md` (раздел «Возможности», пункт «Переводчик»)
- Test: `test/translate_screen_test.dart`

**Interfaces:**
- Consumes: всё из Task 1 (`_editing`, `_applyEdit`, очередь ответов канала — паттерн `replies` из теста «поздний локальный ответ после смены направления»).
- Produces: контракт — начало `_translate` закрывает правку (`_editing = false`), поэтому смена ввода/режима/направления гасит режим правки единой точкой.

- [ ] **Step 1: Write the failing tests**

```dart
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

testWidgets('новый ввод закрывает правку и сбрасывает её к свежему переводу', (
  tester,
) async {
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
});
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/translate_screen_test.dart --plain-name 'новый ввод закрывает правку и сбрасывает её к свежему переводу'`
Expected: FAIL — «Готово» остаётся на экране после свежего перевода (правка не гаснет).
Тест «пустая правка» может пройти уже сейчас (поведение следует из задачи 1) — тогда он фиксирует контракт, отдельный фикс не нужен.

- [ ] **Step 3: Implement reset in `_translate`**

В начальном `setState` метода `_translate` (там, где `_loading = true; _error = null;`) добавить `_editing = false;`. Одна точка гасит правку при любом новом запросе: новый ввод (дебаунс), смена режима, смена направления.

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/translate_screen_test.dart`
Expected: PASS (все).

- [ ] **Step 5: README + полный набор + analyze + commit**

В `README.md` в пункте «Переводчик» добавить: перевод можно переписать своим вариантом (✎) до сохранения — в словарь уйдёт он.

```bash
flutter test && flutter analyze && dart format lib/screens/translate_screen.dart --output=none --set-exit-if-changed
git add lib/screens/translate_screen.dart test/translate_screen_test.dart README.md
git commit -m "Свой перевод: пустая правка — отмена, правка гаснет при новом запросе"
```

Run: `flutter test && flutter analyze` — Expected: весь набор зелёный, анализатор чист.
