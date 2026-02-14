/// Statistics domain models for profile page.

class LanguageStat {
  final String languageCode;
  final int lemmaCount;
  final int exerciseCount;
  final int lessonCount;
  final int uniqueWordsCount;
  final int cardsMade;
  final int graduatedCount;

  LanguageStat({
    required this.languageCode,
    required this.lemmaCount,
    required this.exerciseCount,
    required this.lessonCount,
    this.uniqueWordsCount = 0,
    this.cardsMade = 0,
    this.graduatedCount = 0,
  });

  factory LanguageStat.fromJson(Map<String, dynamic> json) {
    return LanguageStat(
      languageCode: json['language_code'] as String,
      lemmaCount: json['lemma_count'] as int,
      exerciseCount: json['exercise_count'] as int,
      lessonCount: json['lesson_count'] as int,
      uniqueWordsCount: json['unique_words_count'] as int? ?? 0,
      cardsMade: json['cards_made'] as int? ?? 0,
      graduatedCount: json['graduated_count'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'language_code': languageCode,
      'lemma_count': lemmaCount,
      'exercise_count': exerciseCount,
      'lesson_count': lessonCount,
      'unique_words_count': uniqueWordsCount,
      'cards_made': cardsMade,
      'graduated_count': graduatedCount,
    };
  }
}

class SummaryStats {
  final List<LanguageStat> languageStats;

  SummaryStats({
    required this.languageStats,
  });

  factory SummaryStats.fromJson(Map<String, dynamic> json) {
    return SummaryStats(
      languageStats: (json['language_stats'] as List<dynamic>)
          .map((item) => LanguageStat.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'language_stats': languageStats.map((stat) => stat.toJson()).toList(),
    };
  }
}

class LeitnerBinData {
  final int bin;
  final int count;
  final int countDue;
  final int countNotDue;

  LeitnerBinData({
    required this.bin,
    required this.count,
    this.countDue = 0,
    this.countNotDue = 0,
  });

  factory LeitnerBinData.fromJson(Map<String, dynamic> json) {
    return LeitnerBinData(
      bin: json['bin'] as int,
      count: json['count'] as int,
      countDue: json['count_due'] as int? ?? 0,
      countNotDue: json['count_not_due'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bin': bin,
      'count': count,
      'count_due': countDue,
      'count_not_due': countNotDue,
    };
  }
}

class LeitnerDistribution {
  final String languageCode;
  final List<LeitnerBinData> distribution;
  /// Concepts (after filter) with no user_lemma for this user/language ("new" cards).
  final int newConceptsCount;
  /// Earliest next_review_at among lemmas that are not due (learning language).
  final DateTime? firstNextReviewAt;

  LeitnerDistribution({
    required this.languageCode,
    required this.distribution,
    this.newConceptsCount = 0,
    this.firstNextReviewAt,
  });

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      try {
        final s = value.trim();
        if (s.isEmpty) return null;
        final hasTz = s.endsWith('Z') || s.contains('+') || RegExp(r'-\d{2}:?\d{2}$').hasMatch(s);
        return DateTime.parse(hasTz ? s : '${s}Z').toLocal();
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  factory LeitnerDistribution.fromJson(Map<String, dynamic> json) {
    return LeitnerDistribution(
      languageCode: json['language_code'] as String,
      distribution: (json['distribution'] as List<dynamic>?)
              ?.map((item) => LeitnerBinData.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      newConceptsCount: json['new_concepts_count'] as int? ?? 0,
      firstNextReviewAt: _parseDateTime(json['first_next_review_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'language_code': languageCode,
      'distribution': distribution.map((data) => data.toJson()).toList(),
      'new_concepts_count': newConceptsCount,
      if (firstNextReviewAt != null) 'first_next_review_at': firstNextReviewAt!.toIso8601String(),
    };
  }
}

class PracticeDailyData {
  final String date;
  final int count;

  PracticeDailyData({
    required this.date,
    required this.count,
  });

  factory PracticeDailyData.fromJson(Map<String, dynamic> json) {
    return PracticeDailyData(
      date: json['date'] as String,
      count: json['count'] as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'date': date,
      'count': count,
    };
  }
}

class LanguagePracticeData {
  final String languageCode;
  final List<PracticeDailyData> dailyData;

  LanguagePracticeData({
    required this.languageCode,
    required this.dailyData,
  });

  factory LanguagePracticeData.fromJson(Map<String, dynamic> json) {
    return LanguagePracticeData(
      languageCode: json['language_code'] as String,
      dailyData: (json['daily_data'] as List<dynamic>)
          .map((item) => PracticeDailyData.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'language_code': languageCode,
      'daily_data': dailyData.map((data) => data.toJson()).toList(),
    };
  }
}

class PracticeDaily {
  final List<LanguagePracticeData> languageData;

  PracticeDaily({
    required this.languageData,
  });

  factory PracticeDaily.fromJson(Map<String, dynamic> json) {
    return PracticeDaily(
      languageData: (json['language_data'] as List<dynamic>)
          .map((item) => LanguagePracticeData.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'language_data': languageData.map((data) => data.toJson()).toList(),
    };
  }
}

// Keep old names for backward compatibility
typedef ExerciseDailyData = PracticeDailyData;
typedef LanguageExerciseData = LanguagePracticeData;
typedef ExercisesDaily = PracticeDaily;

