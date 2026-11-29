import 'dart:convert';

import 'package:http/http.dart' as http;

/// Вариант из словаря переводчика: часть речи и список переводов.
class DictEntry {
  const DictEntry({required this.pos, required this.terms});

  final String pos;
  final List<String> terms;
}

/// Результат перевода: текст, направление и словарные варианты.
class Translation {
  const Translation({
    required this.input,
    required this.output,
    required this.from,
    required this.to,
    required this.dict,
  });

  final String input;
  final String output;
  final String from;
  final String to;
  final List<DictEntry> dict;
}

/// Переводчик через бесплатный открытый эндпоинт Google Translate
/// (без ключа и лимитов для личного использования).
class TranslatorService {
  TranslatorService._();

  static const _host = 'translate.googleapis.com';

  /// Подмена HTTP-клиента в тестах; в приложении всегда null.
  static http.Client? clientOverride;

  static http.Client? _client;

  static http.Client get _http => clientOverride ?? (_client ??= http.Client());

  static const _posRu = {
    'noun': 'сущ.',
    'verb': 'глаг.',
    'adjective': 'прил.',
    'adverb': 'нареч.',
    'pronoun': 'мест.',
    'preposition': 'предл.',
    'conjunction': 'союз',
    'interjection': 'межд.',
    'numeral': 'числ.',
    'phrase': 'фраза',
    'name': 'имя',
  };

  /// Русское название части речи для показа в списке вариантов.
  static String posLabel(String pos) => _posRu[pos] ?? pos;

  /// Определяет, выглядит ли текст как русский (кириллица преобладает).
  static bool looksRussian(String text) {
    var ru = 0;
    var en = 0;
    for (final ch in text.runes) {
      if (ch >= 0x0400 && ch <= 0x04FF) {
        ru++;
      } else if ((ch >= 0x41 && ch <= 0x5A) || (ch >= 0x61 && ch <= 0x7A)) {
        en++;
      }
    }
    if (ru == 0 && en == 0) return false;
    return ru >= en;
  }

  static Future<Translation> translate(
    String input, {
    required String from,
    required String to,
  }) async {
    final uri = Uri.https(_host, '/translate_a/single', {
      'client': 'gtx',
      'sl': from,
      'tl': to,
      'dt': ['t', 'bd'],
      'dj': '1',
      'q': input,
    });
    final res = await _http
        .get(
          uri,
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36',
          },
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw Exception('HTTP ${res.statusCode}');
    }
    final data =
        jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final sentences = (data['sentences'] as List?) ?? const [];
    final output = sentences
        .whereType<Map>()
        .map((s) => (s['trans'] ?? '') as String)
        .join();
    if (output.trim().isEmpty) {
      throw Exception('Пустой ответ переводчика');
    }
    final dict = ((data['dict'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => DictEntry(
              pos: (e['pos'] ?? '') as String,
              terms: ((e['terms'] as List?) ?? const [])
                  .whereType<String>()
                  .toList(),
            ))
        .where((d) => d.terms.isNotEmpty)
        .toList();
    return Translation(
      input: input,
      output: output,
      from: from,
      to: to,
      dict: dict,
    );
  }
}
