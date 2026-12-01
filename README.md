# Слово — англ ⇄ рус

Персональный переводчик с сохранением слов для заучивания.
Одна кодовая база Flutter — сборки под **macOS** и **Android**.

## Возможности

- **Переводчик** — живой перевод в обе стороны (английский ⇄ русский),
  направление определяется по языку ввода. Два движка на выбор:
  - **локально** — нейросеть на устройстве: Android — ML Kit On-Device
    Translation (~30 МБ модель, скачивается при первом переводе),
    macOS 26+ — системный Translation framework. Мгновенно, офлайн,
    текст не покидает устройство;
  - **онлайн** — открытый эндпоинт Google Translate: словарные варианты
    для одиночных слов и чуть точнее на сложных фразах.
- **Слова** — сохранённые пары: поиск, отметка «выучено», удаление с отменой.
  Хранятся локально (SharedPreferences); повреждённые записи при загрузке
  пропускаются, сырые данные остаются в резервном ключе `saved_words_corrupt`.
- **Тренировка** — флеш-карточки: случайная сторона, «Знаю» / «Ещё учить»,
  повторение уже выученных.

## Запуск

> **macOS при первом открытии скачанного приложения** Gatekeeper может
> предупредить о неподписанном разработчике. Это нормально: приложение
> не нотаризировано (нет учётки Apple Developer). Разблокировка — одна
> команда в Терминале:
>
> ```sh
> xattr -dr com.apple.quarantine /Applications/Слово.app
> ```
>
> либо «Системные настройки → Конфиденциальность и безопасность →
> Открыть в любом случае».

```sh
flutter pub get
flutter run -d macos          # или: flutter build macos --release
flutter build apk --release   # Android: build/app/outputs/flutter-apk/app-release.apk
```

## Проверки

```sh
flutter analyze                 # статический анализ
flutter test                    # юнит-тесты + золотые скриншоты
dart run tool/probe_translate.dart   # проверка живого эндпоинта перевода
```

Скриншоты-эталоны перегенерируются командой
`flutter test --update-goldens test/golden_test.dart` (нужен только при
изменении интерфейса).

## Структура

- `lib/services/translator.dart` — клиент и парсер переводчика (чистый Dart)
- `lib/services/local_engine.dart` — локальная нейросеть: ML Kit на Android,
  Translation framework на macOS 26+ (MethodChannel)
- `lib/services/word_store.dart` — хранилище слов (ChangeNotifier)
- `lib/services/settings.dart` — режим переводчика (локальный/онлайн)
- `lib/screens/` — переводчик, словарь, тренировка, оболочка с навигацией
- `lib/widgets/note_block.dart` — блок-«лист тетради»: общий контейнер
- `lib/theme.dart` — дизайн-токены: «две чернила» (синее — английское,
  красное — русское, зелёный — «зачёт»), линовка и красное поле тетради;
  шрифты (Unbounded, IBM Plex) вшиты в `assets/fonts`
- `tool/make_icon.swift` — генератор иконки приложения
- `tool/probe_translate.dart`, `tool/probe_apple_translation.swift` —
  живые проверки онлайн-эндпоинта и системного перевода
