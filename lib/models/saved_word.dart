import 'package:flutter/foundation.dart';

/// Слово, сохранённое для заучивания. Хранит обе стороны пары:
/// английский текст и русский перевод — независимо от того,
/// в каком направлении делался перевод.
@immutable
class SavedWord {
  const SavedWord({
    required this.id,
    required this.en,
    required this.ru,
    required this.createdAt,
    this.learned = false,
  });

  final String id;
  final String en;
  final String ru;
  final bool learned;

  /// Микросекунды с эпохи — для сортировки «новые сверху».
  final int createdAt;

  factory SavedWord.fromJson(Map<dynamic, dynamic> json) => SavedWord(
        id: json['id'] as String,
        en: json['en'] as String,
        ru: json['ru'] as String,
        learned: (json['learned'] ?? false) as bool,
        createdAt: (json['createdAt'] ?? 0) as int,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'en': en,
        'ru': ru,
        'learned': learned,
        'createdAt': createdAt,
      };

  SavedWord copyWith({bool? learned}) => SavedWord(
        id: id,
        en: en,
        ru: ru,
        learned: learned ?? this.learned,
        createdAt: createdAt,
      );
}
