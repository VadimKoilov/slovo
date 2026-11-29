import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

/// Палитра «двух чернил»: школьная тетрадь, синяя и красная ручка.
/// Синие чернила — английский, красные — русский, зелёный — «зачёт».
abstract final class Inks {
  static const paper = Color(0xFFF7F6F2); // фон-«стол»
  static const block = Color(0xFFFEFDFB); // лист тетради
  static const inkBlue = Color(0xFF2743A6); // синяя ручка: английский
  static const penRed = Color(0xFFC0303A); // красная ручка: русский
  static const graphite = Color(0xFF22252A);
  static const muted = Color(0xFF7C828C);
  static const zachet = Color(0xFF2F7D52); // «выучено»
  static const ruled = Color(0x122743A6); // линовка листа
  static const margin = Color(0x30C0303A); // красное поле листа
  static const hairline = Color(0x1F22252A); // тонкие рамки
}

/// Типографика: Unbounded — вывеска и заголовки; IBM Plex Serif —
/// словарные статьи (головной слов и перевод); IBM Plex Sans — интерфейс.
abstract final class Type {
  static TextStyle wordmark(double size) => GoogleFonts.unbounded(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: Inks.graphite,
        height: 1.1,
      );

  static final TextStyle sectionTitle = GoogleFonts.unbounded(
    fontSize: 20,
    fontWeight: FontWeight.w500,
    color: Inks.graphite,
    height: 1.2,
  );

  static final TextStyle headword = GoogleFonts.ibmPlexSerif(
    fontSize: 30,
    fontWeight: FontWeight.w600,
    height: 1.3,
    color: Inks.graphite,
  );

  static final TextStyle translation = GoogleFonts.ibmPlexSerif(
    fontSize: 22,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: Inks.penRed,
  );

  static final TextStyle entrySmall = GoogleFonts.ibmPlexSerif(
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: Inks.inkBlue,
  );

  static final TextStyle entrySub = GoogleFonts.ibmPlexSerif(
    fontSize: 14,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: Inks.penRed,
  );

  static final TextStyle bodyLarge = GoogleFonts.ibmPlexSans(
    fontSize: 17,
    height: 1.5,
    color: Inks.graphite,
  );

  static final TextStyle body = GoogleFonts.ibmPlexSans(
    fontSize: 14.5,
    height: 1.5,
    color: Inks.graphite,
  );

  static final TextStyle label = GoogleFonts.ibmPlexSans(
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    height: 1.35,
    color: Inks.muted,
  );

  static final TextStyle chip = GoogleFonts.ibmPlexSans(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    height: 1.3,
    color: Inks.graphite,
  );

  static final TextStyle button = GoogleFonts.ibmPlexSans(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
}
