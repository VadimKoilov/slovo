// Общая подготовка шрифтов для виджет-тестов.
import 'dart:convert';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Вызывается из main() каждого файла с testWidgets: запрещает сетевой
/// фетчинг и прогревает все вшитые шрифты до первого теста.
///
/// Прогрев обязателен: конструирование стиля google_fonts запускает
/// асинхронную загрузку из ассетов. Если она доезжает посреди теста,
/// движок рассылает «fonts changed», а рендер-объекты планируют
/// frame-callback релайаута — он переживает разборку дерева и валит
/// тест («animation is still running»), а золотые скриншоты зависят от
/// того, успел ли шрифт загрузиться к кадру съёмки.
void setupTestFonts() {
  GoogleFonts.config.allowRuntimeFetching = false;
  setUpAll(() async {
    await TestWidgetsFlutterBinding.instance.runAsync(() async {
      // Списки повторяют содержимое assets/fonts: прогреваем только
      // вшитые варианты, чтобы не ловить ошибки загрузки отсутствующих.
      final families = <TextStyle Function(FontWeight), List<FontWeight>>{
        (w) => GoogleFonts.ibmPlexSans(fontWeight: w): const [
          FontWeight.w400,
          FontWeight.w500,
          FontWeight.w600,
          FontWeight.w700,
        ],
        (w) => GoogleFonts.ibmPlexSerif(fontWeight: w): const [
          FontWeight.w400,
          FontWeight.w500,
          FontWeight.w600,
        ],
        (w) => GoogleFonts.unbounded(fontWeight: w): const [
          FontWeight.w400,
          FontWeight.w500,
          FontWeight.w700,
        ],
      };
      families.forEach((family, weights) {
        for (final w in weights) {
          family(w);
        }
      });
      GoogleFonts.ibmPlexSansTextTheme();
      await Future<void>.delayed(const Duration(milliseconds: 300));

      // Иконочный шрифт движок в тестовой среде сам не регистрирует:
      // без этого в эталонах вместо иконок — «тофу»-квадраты.
      final manifest = jsonDecode(
        await rootBundle.loadString('FontManifest.json'),
      ) as List<dynamic>;
      for (final entry in manifest.cast<Map<String, dynamic>>()) {
        final loader = FontLoader(entry['family'] as String);
        for (final font
            in (entry['fonts'] as List<dynamic>? ?? const [])
                .cast<Map<String, dynamic>>()) {
          loader.addFont(
            Future.value(await rootBundle.load(font['asset'] as String)),
          );
        }
        await loader.load();
      }
    });
  });
}
