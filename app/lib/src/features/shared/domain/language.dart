class Language {
  final String code;
  final String name;
  final bool hasGender;
  final bool hasMultipleArticles;
  final bool hasTts;
  final String category;

  /// Regional variants of one language share a group (en and us: "english"); null: none.
  final String? variantGroup;

  Language({
    required this.code,
    required this.name,
    required this.hasGender,
    required this.hasMultipleArticles,
    this.hasTts = false,
    this.category = 'living',
    this.variantGroup,
  });

  /// Ancient and fictional languages are for learning only: nobody speaks
  /// them natively, so the native-language pickers leave them out.
  bool get canBeNative => category == 'living';

  /// Whether [other] and this can be a native and a learning language: never one language
  /// twice, never two variants of one language (British and American English). The API
  /// refuses the same pairs.
  bool canPairWith(Language other) =>
      code != other.code && (variantGroup == null || variantGroup != other.variantGroup);

  factory Language.fromJson(Map<String, dynamic> json) {
    final normalizedCode = (json['code'] as String).trim().toLowerCase();
    return Language(
      code: normalizedCode,
      name: json['name'] as String,
      hasGender: json['has_gender'] as bool? ?? false,
      hasMultipleArticles: json['has_multiple_articles'] as bool? ?? false,
      hasTts: json['has_tts'] as bool? ?? false,
      category: (json['category'] as String?)?.trim().toLowerCase() ?? 'living',
      variantGroup: (json['variant_group'] as String?)?.trim().toLowerCase(),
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
      'variant_group': variantGroup,
    };
  }
}

/// The [languages] that can pair with the language of [code] (see [Language.canPairWith]);
/// all of them when [code] is not one of them. [keep] stays in even when it cannot pair.
List<Language> languagesPairableWith(
  List<Language> languages,
  String? code, {
  String? keep,
}) {
  final wanted = code?.trim().toLowerCase() ?? '';
  Language? other;
  for (final l in languages) {
    if (l.code == wanted) other = l;
  }
  if (other == null) return languages;
  final pair = other;
  return [
    for (final l in languages)
      if (l.code == keep || l.canPairWith(pair)) l,
  ];
}
