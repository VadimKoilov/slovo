import 'package:shared_preferences/shared_preferences.dart';

/// Мелкие настройки приложения (сейчас — режим переводчика).
class Settings {
  Settings(this._prefs);

  final SharedPreferences _prefs;
  static const _engineKey = 'engine_mode';
  static const _engineModes = {'local', 'online'};

  /// 'local' или 'online'; по умолчанию локальный — мгновенно и офлайн.
  /// Битое значение (ручная правка хранилища) молча откатывается на
  /// локальный, а не уводит в онлайн.
  String get engineMode {
    final value = _prefs.getString(_engineKey);
    return _engineModes.contains(value) ? value! : 'local';
  }

  /// Сбой записи не роняет переключение: режим применён в интерфейсе,
  /// а после перезапуска вернётся прежнее сохранённое значение.
  set engineMode(String value) {
    _prefs.setString(_engineKey, value).catchError((_) => false);
  }
}
