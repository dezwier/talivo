class Language {
  final String code;
  final String name;
  final bool hasGender;
  final bool hasMultipleArticles;

  Language({
    required this.code,
    required this.name,
    required this.hasGender,
    required this.hasMultipleArticles,
  });

  factory Language.fromJson(Map<String, dynamic> json) {
    final normalizedCode = (json['code'] as String).trim().toLowerCase();
    return Language(
      code: normalizedCode,
      name: json['name'] as String,
      hasGender: json['has_gender'] as bool? ?? false,
      hasMultipleArticles: json['has_multiple_articles'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'code': code,
      'name': name,
      'has_gender': hasGender,
      'has_multiple_articles': hasMultipleArticles,
    };
  }
}

