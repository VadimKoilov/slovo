import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// Локальный перевод нейросетью на устройстве.
///
/// Android — ML Kit On-Device Translation (модель ~30 МБ на язык,
/// плагин скачивает её сам при первом переводе). macOS 26+ — системный
/// Translation framework (TranslationSession через MethodChannel).
class LocalEngine {
  LocalEngine();

  static const _channel = MethodChannel('dev.slovo/local_translate');

  /// Диапазоны письменностей, которые не могут встретиться в переводе
  /// на английский или русский. Нейросети на устройстве (системная на
  /// macOS, ML Kit на Android) иногда вставляют чужие знаки: например,
  /// «skating rink» → «зала溜жки на коньках» (U+6E9C). Такой ответ —
  /// сбой модели, а не перевод.
  static const _foreignRanges = [
    [0x0590, 0x05FF], // иврит
    [0x0600, 0x06FF], // арабский
    [0x0750, 0x077F], // арабский, дополнение
    [0x08A0, 0x08FF], // арабский, расширенный
    [0x0900, 0x097F], // деванагари
    [0x0E00, 0x0E7F], // тайский
    [0x1100, 0x11FF], // хангыль джамо
    [0x3000, 0x303F], // CJK-пунктуация
    [0x3040, 0x309F], // хирагана
    [0x30A0, 0x30FF], // катакана
    [0x3400, 0x4DBF], // CJK, расширение A
    [0x4E00, 0x9FFF], // CJK, основной блок
    [0xAC00, 0xD7AF], // хангыль слоги
    [0xF900, 0xFAFF], // CJK-совместимость
  ];

  /// true, если в тексте есть знаки письменностей, невозможных для en⇄ru.
  static bool hasForeignScript(String text) {
    for (final ch in text.runes) {
      for (final r in _foreignRanges) {
        if (ch >= r[0] && ch <= r[1]) return true;
      }
    }
    return false;
  }

  Future<String> translate(
    String text, {
    required String from,
    required String to,
  }) async {
    final String output;
    if (Platform.isMacOS) {
      output = await _translateMacos(text, from, to);
    } else if (Platform.isAndroid) {
      output = await _translateAndroid(text, from, to);
    } else {
      throw Exception('Локальный перевод недоступен на этой платформе');
    }
    if (hasForeignScript(output)) {
      throw Exception('Локальный перевод вернул нечитаемый текст');
    }
    return output;
  }

  Future<String> _translateMacos(String text, String from, String to) async {
    try {
      final output =
          await _channel.invokeMethod<String>('translate', {
            'text': text,
            'from': from,
            'to': to,
          }) ??
          '';
      // null или пустая строка от канала — сбой, а не перевод: экран
      // должен показать карточку ошибки, как на онлайн-движке.
      if (output.trim().isEmpty) {
        throw Exception('Пустой ответ локального переводчика');
      }
      return output;
    } on PlatformException catch (e) {
      throw Exception(e.message ?? 'Локальный перевод недоступен');
    }
  }

  Future<String> _translateAndroid(String text, String from, String to) async {
    final source = from == 'ru'
        ? TranslateLanguage.russian
        : TranslateLanguage.english;
    final target = to == 'ru'
        ? TranslateLanguage.russian
        : TranslateLanguage.english;
    final translator = OnDeviceTranslator(
      sourceLanguage: source,
      targetLanguage: target,
    );
    try {
      // Нативная сторона сама вызывает downloadModelIfNeeded перед переводом.
      return await translator.translateText(text);
    } on PlatformException catch (e) {
      throw Exception(e.message ?? 'Не удалось перевести локально');
    } finally {
      translator.close();
    }
  }
}
