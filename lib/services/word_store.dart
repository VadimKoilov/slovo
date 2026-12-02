import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/saved_word.dart';

/// Локальное хранилище сохранённых слов: JSON в SharedPreferences.
/// Все экраны слушают этот ChangeNotifier.
class WordStore extends ChangeNotifier {
  WordStore(this._prefs);

  final SharedPreferences _prefs;
  static const _key = 'saved_words';

  final List<SavedWord> _words = [];

  List<SavedWord> get words => List.unmodifiable(_words);
  List<SavedWord> get toLearn => _words.where((w) => !w.learned).toList();
  List<SavedWord> get learned => _words.where((w) => w.learned).toList();

  /// Загружает словарь. Повреждённые записи пропускаются, а сырые данные
  /// копятся в резервный ключ — одна плохая запись не стирает словарь.
  /// Сбой записи (например, переполненный диск) не роняет запуск:
  /// распознанные слова остаются в памяти, резерв дозапишется при
  /// следующем удачном запуске.
  Future<void> load() async {
    final raw = _prefs.getString(_key);
    if (raw != null) {
      try {
        final list = jsonDecode(raw) as List;
        final parsed = <SavedWord>[];
        var corrupt = false;
        for (final e in list) {
          try {
            parsed.add(SavedWord.fromJson(e as Map));
          } catch (_) {
            corrupt = true;
          }
        }
        _words
          ..clear()
          ..addAll(parsed);
        if (corrupt) {
          await _backupRaw(raw);
          // Начисто переписываем основной ключ очищенным списком.
          try {
            await _persist();
          } catch (_) {}
        }
      } catch (_) {
        // JSON не читается целиком: ничего не перезаписываем,
        // сырую строку оставляем в резерве.
        await _backupRaw(raw);
      }
    }
    notifyListeners();
  }

  /// Сырьё — в резервный ключ. Сбой записи молча пропускается.
  Future<void> _backupRaw(String raw) async {
    try {
      await _prefs.setString('${_key}_corrupt', raw);
    } catch (_) {}
  }

  bool contains(String en, String ru) => _words.any(
    (w) =>
        w.en.toLowerCase() == en.toLowerCase() &&
        w.ru.toLowerCase() == ru.toLowerCase(),
  );

  /// Добавляет пару; false — если она уже в словаре (без учёта регистра).
  Future<bool> add(String en, String ru) async {
    if (contains(en, ru)) return false;
    _words.insert(
      0,
      SavedWord(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        en: en,
        ru: ru,
        createdAt: DateTime.now().microsecondsSinceEpoch,
      ),
    );
    await _persist();
    notifyListeners();
    return true;
  }

  Future<void> toggleLearned(String id) async {
    final i = _words.indexWhere((w) => w.id == id);
    if (i == -1) return;
    _words[i] = _words[i].copyWith(learned: !_words[i].learned);
    await _persist();
    notifyListeners();
  }

  /// Удаляет слово и возвращает его для отмены; null — если не нашлось.
  Future<SavedWord?> remove(String id) async {
    final i = _words.indexWhere((w) => w.id == id);
    if (i == -1) return null;
    final word = _words.removeAt(i);
    await _persist();
    notifyListeners();
    return word;
  }

  /// Возвращает удалённое слово на место по времени создания.
  Future<void> restore(SavedWord word) async {
    final i = _words.indexWhere((w) => w.createdAt < word.createdAt);
    _words.insert(i == -1 ? _words.length : i, word);
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() => _prefs.setString(
    _key,
    jsonEncode(_words.map((w) => w.toJson()).toList()),
  );
}
