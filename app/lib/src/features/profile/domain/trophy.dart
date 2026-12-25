/// Domain model for a single leaderboard trophy (learn/graduate, in symbols/words/rules, week/month/year).
class Trophy {
  final int id;
  final String category; // "learn" | "graduate" (legacy "write" is hidden)
  final String subject; // "symbols" | "words" | "rules" (StudyMode.subject)
  final String periodType; // "week" | "month" | "year"
  final String periodStart; // ISO date string
  final String? languageCode; // null = all languages
  final int rank; // 1, 2, or 3

  Trophy({
    required this.id,
    required this.category,
    this.subject = 'words',
    required this.periodType,
    required this.periodStart,
    this.languageCode,
    required this.rank,
  });

  /// Trophies of one language, subject, category and period show as one cup with a count.
  String get groupKey => '${languageCode ?? ''}_${subject}_${category}_$periodType';

  /// [trophies] by [groupKey], in the order each group first appears.
  static List<List<Trophy>> grouped(Iterable<Trophy> trophies) {
    final groups = <String, List<Trophy>>{};
    for (final trophy in trophies) {
      groups.putIfAbsent(trophy.groupKey, () => []).add(trophy);
    }
    return groups.values.toList();
  }

  factory Trophy.fromJson(Map<String, dynamic> json) {
    return Trophy(
      id: json['id'] as int,
      category: json['category'] as String,
      subject: json['subject'] as String? ?? 'words',
      periodType: json['period_type'] as String,
      periodStart: json['period_start'] as String,
      languageCode: json['language_code'] as String?,
      rank: json['rank'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'subject': subject,
        'period_type': periodType,
        'period_start': periodStart,
        'language_code': languageCode,
        'rank': rank,
      };
}
