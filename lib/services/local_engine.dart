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

  Future<String> translate(
    String text, {
    required String from,
    required String to,
  }) async {
    if (Platform.isMacOS) {
      return _translateMacos(text, from, to);
    }
    if (Platform.isAndroid) {
      return _translateAndroid(text, from, to);
    }
    throw Exception('Локальный перевод недоступен на этой платформе');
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
