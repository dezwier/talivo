class Language {
  final String code;
  final String name;
  final bool hasGender;
  final bool hasMultipleArticles;
  final bool hasTts;
  final String category;

  Language({
    required this.code,
    required this.name,
    required this.hasGender,
    required this.hasMultipleArticles,
    this.hasTts = false,
    this.category = 'living',
  });

  /// Ancient and fictional languages are for learning only: nobody speaks
  /// them natively, so the native-language pickers leave them out.
  bool get canBeNative => category == 'living';

  factory Language.fromJson(Map<String, dynamic> json) {
    final normalizedCode = (json['code'] as String).trim().toLowerCase();
    return Language(
      code: normalizedCode,
      name: json['name'] as String,
      hasGender: json['has_gender'] as bool? ?? false,
      hasMultipleArticles: json['has_multiple_articles'] as bool? ?? false,
      hasTts: json['has_tts'] as bool? ?? false,
      category: (json['category'] as String?)?.trim().toLowerCase() ?? 'living',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'name': name,
      'has_gender': hasGender,
      'has_multiple_articles': hasMultipleArticles,
      'has_tts': hasTts,
      'category': category,
    };
  }
}
