import 'package:shared_preferences/shared_preferences.dart';

/// Мелкие настройки приложения (сейчас — режим переводчика).
class Settings {
  Settings(this._prefs);

  final SharedPreferences _prefs;
  static const _engineKey = 'engine_mode';

  /// 'local' или 'online'; по умолчанию локальный — мгновенно и офлайн.
  String get engineMode => _prefs.getString(_engineKey) ?? 'local';

  set engineMode(String value) => _prefs.setString(_engineKey, value);
}
