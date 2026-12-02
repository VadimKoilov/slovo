// Проверка реального эндпоинта переводчика (вне flutter_test, сеть доступна).
// Запуск: dart run tool/probe_translate.dart
// ignore_for_file: avoid_print
import 'package:slovo/services/translator.dart';

Future<void> main() async {
  final en = await TranslatorService.translate(
    'let you in',
    from: 'en',
    to: 'ru',
  );
  print('en→ru: "${en.input}" → "${en.output}"');
  print(
    'варианты: ${en.dict.map((d) => "${TranslatorService.posLabel(d.pos)}: ${d.terms.take(3).join(", ")}").join(" | ")}',
  );

  final ru = await TranslatorService.translate(
    'чем скорее, тем лучше',
    from: 'ru',
    to: 'en',
  );
  print('ru→en: "${ru.input}" → "${ru.output}"');

  final phrase = await TranslatorService.translate(
    'The sooner, the better',
    from: 'en',
    to: 'ru',
  );
  print('фраза: "${phrase.output}"');
}
