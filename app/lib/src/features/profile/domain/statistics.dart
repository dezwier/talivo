/// Statistics domain models for profile page.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;

class LanguageStat {
  final String languageCode;
  final int lemmaCount;
  final int exerciseCount;
  final int lessonCount;
  final int uniqueWordsCount;
  final int uniqueLearningWordsCount;
  final int cardsMade;
  final int graduatedCount;

  /// Symbols and rules of the language: whether it has any to learn, how many the user has in
  /// play (learning and graduated) and how many of those are graduated.
  final bool hasSymbols;
  final int symbolsLearningCount;
  final int symbolsGraduatedCount;
  final bool hasRules;
  final int rulesLearningCount;
  final int rulesGraduatedCount;

  /// Phrases (sentence cards) in play and graduated; [uniqueWordsCount] and
  /// [uniqueLearningWordsCount] count word cards only.
  final int phrasesLearningCount;
  final int phrasesGraduatedCount;

  LanguageStat({
    required this.languageCode,
    required this.lemmaCount,
    required this.exerciseCount,
    required this.lessonCount,
    this.uniqueWordsCount = 0,
    this.uniqueLearningWordsCount = 0,
    this.cardsMade = 0,
    this.graduatedCount = 0,
    this.hasSymbols = false,
    this.symbolsLearningCount = 0,
    this.symbolsGraduatedCount = 0,
    this.hasRules = false,
    this.rulesLearningCount = 0,
    this.rulesGraduatedCount = 0,
    this.phrasesLearningCount = 0,
    this.phrasesGraduatedCount = 0,
  });

  factory LanguageStat.fromJson(Map<String, dynamic> json) {
    return LanguageStat(
      languageCode: json['language_code'] as String,
      lemmaCount: json['lemma_count'] as int,
      exerciseCount: json['exercise_count'] as int,
      lessonCount: json['lesson_count'] as int,
      uniqueWordsCount: json['unique_words_count'] as int? ?? 0,
      uniqueLearningWordsCount:
          json['unique_learning_words_count'] as int? ?? 0,
      cardsMade: json['cards_made'] as int? ?? 0,
      graduatedCount: json['graduated_count'] as int? ?? 0,
      hasSymbols: json['has_symbols'] == true,
      symbolsLearningCount: json['symbols_learning_count'] as int? ?? 0,
      symbolsGraduatedCount: json['symbols_graduated_count'] as int? ?? 0,
      hasRules: json['has_rules'] == true,
      rulesLearningCount: json['rules_learning_count'] as int? ?? 0,
      rulesGraduatedCount: json['rules_graduated_count'] as int? ?? 0,
      phrasesLearningCount: json['phrases_learning_count'] as int? ?? 0,
      phrasesGraduatedCount: json['phrases_graduated_count'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'language_code': languageCode,
      'lemma_count': lemmaCount,
      'exercise_count': exerciseCount,
      'lesson_count': lessonCount,
      'unique_words_count': uniqueWordsCount,
      'unique_learning_words_count': uniqueLearningWordsCount,
      'cards_made': cardsMade,
      'graduated_count': graduatedCount,
      'has_symbols': hasSymbols,
      'symbols_learning_count': symbolsLearningCount,
      'symbols_graduated_count': symbolsGraduatedCount,
      'has_rules': hasRules,
      'rules_learning_count': rulesLearningCount,
      'rules_graduated_count': rulesGraduatedCount,
      'phrases_learning_count': phrasesLearningCount,
      'phrases_graduated_count': phrasesGraduatedCount,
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

/// How cards move through Leitner bins: the bin a card graduates at, and how long each bin waits
/// before its next review. The server's platform settings; the defaults stand in for an API that
/// does not send them.
@immutable
class LeitnerSettings {
  const LeitnerSettings({
    this.graduationBin = defaultGraduationBin,
    this.reviewIntervalsHours = defaultReviewIntervalsHours,
    this.reviewIntervalBin8PlusHours = defaultReviewIntervalBin8PlusHours,
  });

  static const defaultGraduationBin = 8;
  static const defaultReviewIntervalsHours = [3, 12, 24, 48, 96, 168, 336];
  static const defaultReviewIntervalBin8PlusHours = 672;

  /// Cards are considered graduated at this bin and above.
  final int graduationBin;

  /// Review intervals in hours for bins 1..7.
  final List<int> reviewIntervalsHours;

  /// Review interval in hours for bin 8; bins 9+ extend by the bin 7→8 gap.
  final int reviewIntervalBin8PlusHours;

  /// `graduation_bin`, `review_intervals_hours`, `review_interval_bin_8_plus_hours`; a missing one
  /// is the default.
  factory LeitnerSettings.fromJson(Map<String, dynamic> json) => LeitnerSettings(
        graduationBin: (json['graduation_bin'] as num?)?.toInt() ?? defaultGraduationBin,
        reviewIntervalsHours: (json['review_intervals_hours'] as List<dynamic>?)
                ?.map((v) => (v as num).toInt())
                .toList() ??
            defaultReviewIntervalsHours,
        reviewIntervalBin8PlusHours:
            (json['review_interval_bin_8_plus_hours'] as num?)?.toInt() ?? defaultReviewIntervalBin8PlusHours,
      );

  int reviewIntervalHoursForBin(int bin) {
    if (reviewIntervalsHours.isEmpty) return reviewIntervalBin8PlusHours;
    if (bin <= 1) return reviewIntervalsHours.first;
    if (bin <= reviewIntervalsHours.length) {
      return reviewIntervalsHours[bin - 1];
    }
    final stepHours = reviewIntervalBin8PlusHours - reviewIntervalsHours.last;
    final extraBins = bin - reviewIntervalsHours.length;
    return reviewIntervalBin8PlusHours + (extraBins - 1) * stepHours;
  }

  @override
  bool operator ==(Object other) =>
      other is LeitnerSettings &&
      other.graduationBin == graduationBin &&
      listEquals(other.reviewIntervalsHours, reviewIntervalsHours) &&
      other.reviewIntervalBin8PlusHours == reviewIntervalBin8PlusHours;

  @override
  int get hashCode => Object.hash(graduationBin, Object.hashAll(reviewIntervalsHours), reviewIntervalBin8PlusHours);
}

class LeitnerDistribution {
  final String languageCode;
  final List<LeitnerBinData> distribution;

  /// Concepts (after filter) with no user_lemma_script row for this user/language ("new" cards).
  final int newConceptsCount;

  /// Earliest next_review_at among lemmas that are not due (learning language).
  final DateTime? firstNextReviewAt;

  /// Cards are considered graduated at this bin and above.
  final int graduationBin;

  /// Review intervals in hours for bins 1..7.
  final List<int> reviewIntervalsHours;

  /// Review interval in hours for bin 8; bins 9+ extend by the bin 7→8 gap.
  final int reviewIntervalBin8PlusHours;

  LeitnerDistribution({
    required this.languageCode,
    required this.distribution,
    this.newConceptsCount = 0,
    this.firstNextReviewAt,
    this.graduationBin = LeitnerSettings.defaultGraduationBin,
    this.reviewIntervalsHours = LeitnerSettings.defaultReviewIntervalsHours,
    this.reviewIntervalBin8PlusHours = LeitnerSettings.defaultReviewIntervalBin8PlusHours,
  });

  /// The Leitner settings the bins were counted with.
  LeitnerSettings get settings => LeitnerSettings(
        graduationBin: graduationBin,
        reviewIntervalsHours: reviewIntervalsHours,
        reviewIntervalBin8PlusHours: reviewIntervalBin8PlusHours,
      );

  /// Bins 0..max(graduation bin, highest bin present); missing bins are empty.
  List<LeitnerBinData> get allBins {
    final byBin = {for (final data in distribution) data.bin: data};
    final maxBin = byBin.keys.fold(graduationBin, (a, b) => a > b ? a : b);
    return [
      for (var bin = 0; bin <= maxBin; bin++)
        byBin[bin] ?? LeitnerBinData(bin: bin, count: 0),
    ];
  }

  /// This distribution with [allBins] as its bins.
  LeitnerDistribution withAllBins() => LeitnerDistribution(
        languageCode: languageCode,
        distribution: allBins,
        newConceptsCount: newConceptsCount,
        firstNextReviewAt: firstNextReviewAt,
        graduationBin: graduationBin,
        reviewIntervalsHours: reviewIntervalsHours,
        reviewIntervalBin8PlusHours: reviewIntervalBin8PlusHours,
      );

  int reviewIntervalHoursForBin(int bin) => settings.reviewIntervalHoursForBin(bin);

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      try {
        final s = value.trim();
        if (s.isEmpty) return null;
        final hasTz = s.endsWith('Z') ||
            s.contains('+') ||
            RegExp(r'-\d{2}:?\d{2}$').hasMatch(s);
        return DateTime.parse(hasTz ? s : '${s}Z').toLocal();
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  factory LeitnerDistribution.fromJson(Map<String, dynamic> json) {
    final settings = LeitnerSettings.fromJson(json);
    return LeitnerDistribution(
      languageCode: json['language_code'] as String,
      distribution: (json['distribution'] as List<dynamic>?)
              ?.map((item) =>
                  LeitnerBinData.fromJson(item as Map<String, dynamic>))
              .toList() ??
          [],
      newConceptsCount: json['new_concepts_count'] as int? ?? 0,
      firstNextReviewAt: _parseDateTime(json['first_next_review_at']),
      graduationBin: settings.graduationBin,
      reviewIntervalsHours: settings.reviewIntervalsHours,
      reviewIntervalBin8PlusHours: settings.reviewIntervalBin8PlusHours,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'language_code': languageCode,
      'distribution': distribution.map((data) => data.toJson()).toList(),
      'new_concepts_count': newConceptsCount,
      if (firstNextReviewAt != null)
        'first_next_review_at': firstNextReviewAt!.toUtc().toIso8601String(),
      'graduation_bin': graduationBin,
      'review_intervals_hours': reviewIntervalsHours,
      'review_interval_bin_8_plus_hours': reviewIntervalBin8PlusHours,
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
          .map((item) =>
              PracticeDailyData.fromJson(item as Map<String, dynamic>))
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
          .map((item) =>
              LanguagePracticeData.fromJson(item as Map<String, dynamic>))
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
