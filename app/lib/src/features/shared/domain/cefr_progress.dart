/// CEFR progress tracks for one learning language.
library;

/// The three things a CEFR level is earned on.
enum CefrTrackKind { vocabulary, theory, communication }

/// Where the user stands on one track, plus what the next level costs.
///
/// Thresholds come from the API so the app never hardcodes them.
class CefrTrackProgress {
  final CefrTrackKind kind;
  final int value;

  /// Highest level reached; null while still below A1.
  final String? level;

  /// Next level to reach; null once the highest level is reached.
  final String? nextLevel;

  /// Value needed for [nextLevel]; null once the highest level is reached.
  final int? nextThreshold;

  final Map<String, int> thresholds;

  const CefrTrackProgress({
    required this.kind,
    required this.value,
    this.level,
    this.nextLevel,
    this.nextThreshold,
    this.thresholds = const {},
  });

  const CefrTrackProgress.empty(this.kind)
      : value = 0,
        level = null,
        nextLevel = null,
        nextThreshold = null,
        thresholds = const {};

  /// Fraction of the way to [nextThreshold]; 1 when the top level is reached.
  double get progress {
    final target = nextThreshold;
    if (target == null || target <= 0) return 1;
    final ratio = value / target;
    if (ratio <= 0) return 0;
    return ratio >= 1 ? 1 : ratio;
  }

  static CefrTrackKind _kindFromJson(String? raw, CefrTrackKind fallback) {
    switch (raw) {
      case 'vocabulary':
        return CefrTrackKind.vocabulary;
      case 'theory':
        return CefrTrackKind.theory;
      case 'communication':
        return CefrTrackKind.communication;
      default:
        return fallback;
    }
  }

  factory CefrTrackProgress.fromJson(
    Map<String, dynamic> json, {
    required CefrTrackKind kind,
  }) {
    final rawThresholds =
        json['thresholds'] as Map<String, dynamic>? ?? const {};
    return CefrTrackProgress(
      kind: _kindFromJson(json['kind'] as String?, kind),
      value: (json['value'] as num?)?.toInt() ?? 0,
      level: json['level'] as String?,
      nextLevel: json['next_level'] as String?,
      nextThreshold: (json['next_threshold'] as num?)?.toInt(),
      thresholds: rawThresholds.map(
        (key, value) => MapEntry(key, (value as num).toInt()),
      ),
    );
  }
}

/// The three tracks for one user and learning language.
class CefrProgress {
  final String languageCode;
  final CefrTrackProgress vocabulary;
  final CefrTrackProgress theory;
  final CefrTrackProgress communication;

  const CefrProgress({
    required this.languageCode,
    required this.vocabulary,
    required this.theory,
    required this.communication,
  });

  const CefrProgress.empty(this.languageCode)
      : vocabulary = const CefrTrackProgress.empty(CefrTrackKind.vocabulary),
        theory = const CefrTrackProgress.empty(CefrTrackKind.theory),
        communication =
            const CefrTrackProgress.empty(CefrTrackKind.communication);

  CefrTrackProgress track(CefrTrackKind kind) {
    switch (kind) {
      case CefrTrackKind.vocabulary:
        return vocabulary;
      case CefrTrackKind.theory:
        return theory;
      case CefrTrackKind.communication:
        return communication;
    }
  }

  factory CefrProgress.fromJson(Map<String, dynamic> json) {
    return CefrProgress(
      languageCode: json['language_code'] as String? ?? '',
      vocabulary: CefrTrackProgress.fromJson(
        json['vocabulary'] as Map<String, dynamic>? ?? const {},
        kind: CefrTrackKind.vocabulary,
      ),
      theory: CefrTrackProgress.fromJson(
        json['theory'] as Map<String, dynamic>? ?? const {},
        kind: CefrTrackKind.theory,
      ),
      communication: CefrTrackProgress.fromJson(
        json['communication'] as Map<String, dynamic>? ?? const {},
        kind: CefrTrackKind.communication,
      ),
    );
  }
}
