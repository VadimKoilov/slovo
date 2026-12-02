import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home.dart';
import 'services/settings.dart';
import 'services/word_store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final store = WordStore(prefs);
  await store.load();
  runApp(SlovoApp(store: store, settings: Settings(prefs)));
}

class SlovoApp extends StatelessWidget {
  const SlovoApp({
    super.key,
    required this.store,
    required this.settings,
    this.practiceRng,
  });

  final WordStore store;
  final Settings settings;

  /// Фиксированный генератор тренировки для детерминированных тестов.
  final Random? practiceRng;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Слово',
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: HomeShell(
        store: store,
        settings: settings,
        practiceRng: practiceRng,
      ),
    );
  }
}

ThemeData _theme() {
  final scheme = ColorScheme.fromSeed(seedColor: Inks.inkBlue)
      .copyWith(surface: Inks.paper);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Inks.paper,
    textTheme: GoogleFonts.ibmPlexSansTextTheme(),
    dividerTheme: const DividerThemeData(color: Inks.hairline, thickness: 1),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Inks.graphite,
      contentTextStyle: GoogleFonts.ibmPlexSans(
        fontSize: 14,
        color: Inks.paper,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}
