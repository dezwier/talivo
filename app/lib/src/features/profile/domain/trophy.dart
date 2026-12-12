/// Domain model for a single leaderboard trophy (write/learn/graduate, week/month/year).
class Trophy {
  final int id;
  final String category; // "learn" | "graduate" (legacy "write" is hidden)
  final String periodType; // "week" | "month" | "year"
  final String periodStart; // ISO date string
  final String? languageCode; // null = all languages
  final int rank; // 1, 2, or 3

  Trophy({
    required this.id,
    required this.category,
    required this.periodType,
    required this.periodStart,
    this.languageCode,
    required this.rank,
  });

  factory Trophy.fromJson(Map<String, dynamic> json) {
    return Trophy(
      id: json['id'] as int,
      category: json['category'] as String,
      periodType: json['period_type'] as String,
      periodStart: json['period_start'] as String,
      languageCode: json['language_code'] as String?,
      rank: json['rank'] as int,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'period_type': periodType,
        'period_start': periodStart,
        'language_code': languageCode,
        'rank': rank,
      };
}
