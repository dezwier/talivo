/// Skill XP tracks and overall CEFR for one learning language.
library;

/// The three skills XP is earned on.
enum CefrTrackKind { vocabulary, theory, communication }

/// One skill: RuneScape-style XP and numeric level (1–99).
class CefrTrackProgress {
  final CefrTrackKind kind;
  final int xp;
  final int level;
  final int xpIntoLevel;
  final int xpToNext;
  final List<CefrXpSource> sources;

  const CefrTrackProgress({
    required this.kind,
    this.xp = 0,
    this.level = 1,
    this.xpIntoLevel = 0,
    this.xpToNext = 0,
    this.sources = const [],
  });

  const CefrTrackProgress.empty(this.kind)
      : xp = 0,
        level = 1,
        xpIntoLevel = 0,
        xpToNext = 0,
        sources = const [];

  /// Fraction of the current level filled; 1 at level 99.
  double get progress {
    if (xpToNext <= 0) return 1;
    final span = xpIntoLevel + xpToNext;
    if (span <= 0) return 1;
    final ratio = xpIntoLevel / span;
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
    return CefrTrackProgress(
      kind: _kindFromJson(json['kind'] as String?, kind),
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      level: (json['level'] as num?)?.toInt() ?? 1,
      xpIntoLevel: (json['xp_into_level'] as num?)?.toInt() ?? 0,
      xpToNext: (json['xp_to_next'] as num?)?.toInt() ?? 0,
      sources: _sourcesFromJson(json['sources']),
    );
  }

  static List<CefrXpSource> _sourcesFromJson(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => CefrXpSource.fromJson(Map<String, dynamic>.from(row)))
        .where((source) => source.count > 0)
        .toList();
  }
}

/// One activity that contributed XP to a skill.
class CefrXpSource {
  final String kind;
  final int count;
  final int xp;

  const CefrXpSource({
    required this.kind,
    this.count = 0,
    this.xp = 0,
  });

  factory CefrXpSource.fromJson(Map<String, dynamic> json) {
    return CefrXpSource(
      kind: json['kind'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      xp: (json['xp'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One requirement toward the next overall CEFR band.
class CefrMilestone {
  final String kind;
  final int current;
  final int target;
  final bool complete;

  const CefrMilestone({
    required this.kind,
    this.current = 0,
    this.target = 0,
    this.complete = false,
  });

  factory CefrMilestone.fromJson(Map<String, dynamic> json) {
    return CefrMilestone(
      kind: json['kind'] as String? ?? '',
      current: (json['current'] as num?)?.toInt() ?? 0,
      target: (json['target'] as num?)?.toInt() ?? 0,
      complete: json['complete'] as bool? ?? false,
    );
  }
}

/// Language-wide CEFR, separate from per-skill XP levels.
class OverallCefrProgress {
  final String? level;
  final String? nextLevel;
  final List<CefrMilestone> milestones;

  const OverallCefrProgress({
    this.level,
    this.nextLevel,
    this.milestones = const [],
  });

  const OverallCefrProgress.empty()
      : level = null,
        nextLevel = 'A1',
        milestones = const [];

  factory OverallCefrProgress.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const OverallCefrProgress.empty();
    final raw = json['milestones'];
    return OverallCefrProgress(
      level: json['level'] as String?,
      nextLevel: json['next_level'] as String?,
      milestones: raw is List
          ? raw
              .whereType<Map>()
              .map(
                (row) => CefrMilestone.fromJson(
                  Map<String, dynamic>.from(row),
                ),
              )
              .toList()
          : const [],
    );
  }
}

/// The three tracks plus overall CEFR for one user and learning language.
class CefrProgress {
  final String languageCode;
  final OverallCefrProgress cefr;
  final CefrTrackProgress vocabulary;
  final CefrTrackProgress theory;
  final CefrTrackProgress communication;

  const CefrProgress({
    required this.languageCode,
    this.cefr = const OverallCefrProgress.empty(),
    required this.vocabulary,
    required this.theory,
    required this.communication,
  });

  const CefrProgress.empty(this.languageCode)
      : cefr = const OverallCefrProgress.empty(),
        vocabulary = const CefrTrackProgress.empty(CefrTrackKind.vocabulary),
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
      cefr: OverallCefrProgress.fromJson(
        json['cefr'] as Map<String, dynamic>?,
      ),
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
