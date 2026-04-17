import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// How topic deck selection is stored when the user has every deck selected.
enum LearnTopicFilterMode { all, subset }

/// Full Learn-tab filter sheet state for one (user, learning language).
class LearnFilterSheetPrefs {
  final LearnTopicFilterMode topicMode;
  final Set<int> topicIds;
  final bool includeWithoutTopic;
  final bool hasImages;
  final bool hasNoImages;
  final bool hasAudio;
  final bool hasNoAudio;
  final bool isComplete;
  final bool isIncomplete;
  final Set<int> leitnerBins;
  final Set<String> learningStatus;
  final Set<String> learningScriptCodes;

  const LearnFilterSheetPrefs({
    required this.topicMode,
    required this.topicIds,
    required this.includeWithoutTopic,
    required this.hasImages,
    required this.hasNoImages,
    required this.hasAudio,
    required this.hasNoAudio,
    required this.isComplete,
    required this.isIncomplete,
    required this.leitnerBins,
    required this.learningStatus,
    required this.learningScriptCodes,
  });

  static const _allowedStatus = {'new', 'due', 'practiced', 'graduated'};

  static const int defaultMaxBinsForFilter = 20;

  Map<String, dynamic> toJson() => {
        'v': 2,
        'topic_mode': topicMode == LearnTopicFilterMode.all ? 'all' : 'subset',
        if (topicMode == LearnTopicFilterMode.subset)
          'topic_ids': topicIds.toList()..sort(),
        'include_without_topic': includeWithoutTopic,
        'has_images': hasImages,
        'has_no_images': hasNoImages,
        'has_audio': hasAudio,
        'has_no_audio': hasNoAudio,
        'is_complete': isComplete,
        'is_incomplete': isIncomplete,
        'leitner_bins': leitnerBins.toList()..sort(),
        'learning_status': (learningStatus.toList()..sort()),
        'learning_script_codes': (learningScriptCodes.toList()..sort()),
      };

  static LearnFilterSheetPrefs? fromJson(Map<String, dynamic> json) {
    final isV2 = json['v'] == 2 || json.containsKey('has_images');
    if (isV2) {
      return _fromV2Like(json);
    }
    return _fromV1TopicOnly(json);
  }

  static LearnFilterSheetPrefs _fromV2Like(Map<String, dynamic> json) {
    final topicModeStr =
        json['topic_mode'] as String? ?? json['mode'] as String? ?? 'all';
    final includeWT = json['include_without_topic'] as bool? ?? true;
    LearnTopicFilterMode topicMode;
    Set<int> topicIds = {};
    if (topicModeStr == 'subset') {
      topicMode = LearnTopicFilterMode.subset;
      final raw = json['topic_ids'] as List<dynamic>? ?? const [];
      topicIds = raw.map((e) => e as int).toSet();
    } else {
      topicMode = LearnTopicFilterMode.all;
    }

    final binsRaw = json['leitner_bins'] as List<dynamic>? ?? const [];
    var bins = binsRaw.map((e) => e as int).toSet();
    bins = bins.where((b) => b >= 1 && b <= defaultMaxBinsForFilter).toSet();
    if (bins.isEmpty) {
      bins =
          Set<int>.from(List.generate(defaultMaxBinsForFilter, (i) => i + 1));
    }

    final statusRaw = json['learning_status'] as List<dynamic>? ?? const [];
    var status = statusRaw.map((e) => e as String).toSet();
    status = status.where(_allowedStatus.contains).toSet();
    if (status.isEmpty) {
      status = Set<String>.from(_allowedStatus);
    }

    final scriptsRaw =
        json['learning_script_codes'] as List<dynamic>? ?? const [];
    final scripts = scriptsRaw
        .map((e) => (e as String).toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();

    return LearnFilterSheetPrefs(
      topicMode: topicMode,
      topicIds: topicIds,
      includeWithoutTopic: includeWT,
      hasImages: json['has_images'] as bool? ?? true,
      hasNoImages: json['has_no_images'] as bool? ?? true,
      hasAudio: json['has_audio'] as bool? ?? true,
      hasNoAudio: json['has_no_audio'] as bool? ?? true,
      isComplete: json['is_complete'] as bool? ?? true,
      isIncomplete: json['is_incomplete'] as bool? ?? true,
      leitnerBins: bins,
      learningStatus: status,
      learningScriptCodes: scripts,
    );
  }

  /// Legacy `learn_topic_filter_v1_` payload: only topic fields.
  static LearnFilterSheetPrefs? _fromV1TopicOnly(Map<String, dynamic> json) {
    final modeStr = json['mode'] as String?;
    final includeWT = json['include_without_topic'] as bool? ?? true;
    if (modeStr == 'all') {
      return LearnFilterSheetPrefs(
        topicMode: LearnTopicFilterMode.all,
        topicIds: const {},
        includeWithoutTopic: includeWT,
        hasImages: true,
        hasNoImages: true,
        hasAudio: true,
        hasNoAudio: true,
        isComplete: true,
        isIncomplete: true,
        leitnerBins:
            Set<int>.from(List.generate(defaultMaxBinsForFilter, (i) => i + 1)),
        learningStatus: Set<String>.from(_allowedStatus),
        learningScriptCodes: const {},
      );
    }
    if (modeStr == 'subset') {
      final raw = json['topic_ids'] as List<dynamic>? ?? const [];
      return LearnFilterSheetPrefs(
        topicMode: LearnTopicFilterMode.subset,
        topicIds: raw.map((e) => e as int).toSet(),
        includeWithoutTopic: includeWT,
        hasImages: true,
        hasNoImages: true,
        hasAudio: true,
        hasNoAudio: true,
        isComplete: true,
        isIncomplete: true,
        leitnerBins:
            Set<int>.from(List.generate(defaultMaxBinsForFilter, (i) => i + 1)),
        learningStatus: Set<String>.from(_allowedStatus),
        learningScriptCodes: const {},
      );
    }
    return null;
  }

  /// True when [selected] covers every id in [allAvailable] (same as "all decks" in UI).
  static bool isFullTopicSelection(Set<int> selected, Set<int> allAvailable) {
    if (allAvailable.isEmpty) return false;
    return selected.length >= allAvailable.length &&
        allAvailable.every(selected.contains);
  }

  /// Build payload to persist from current controller state.
  static LearnFilterSheetPrefs snapshot({
    required Set<int> selectedTopicIds,
    required Set<int> allAvailableTopicIds,
    required bool includeWithoutTopic,
    required bool hasImages,
    required bool hasNoImages,
    required bool hasAudio,
    required bool hasNoAudio,
    required bool isComplete,
    required bool isIncomplete,
    required Set<int> leitnerBins,
    required Set<String> learningStatus,
    required Set<String> learningScriptCodes,
  }) {
    final topicMode = allAvailableTopicIds.isNotEmpty &&
            isFullTopicSelection(selectedTopicIds, allAvailableTopicIds)
        ? LearnTopicFilterMode.all
        : LearnTopicFilterMode.subset;
    return LearnFilterSheetPrefs(
      topicMode: topicMode,
      topicIds: topicMode == LearnTopicFilterMode.subset
          ? Set<int>.from(selectedTopicIds)
          : const {},
      includeWithoutTopic: includeWithoutTopic,
      hasImages: hasImages,
      hasNoImages: hasNoImages,
      hasAudio: hasAudio,
      hasNoAudio: hasNoAudio,
      isComplete: isComplete,
      isIncomplete: isIncomplete,
      leitnerBins: Set<int>.from(leitnerBins),
      learningStatus: Set<String>.from(learningStatus),
      learningScriptCodes: Set<String>.from(learningScriptCodes),
    );
  }
}

/// Local persistence for Learn filter sheet, keyed by user id and learning language code.
class LearnFilterSheetPrefsStore {
  static const String _v2Prefix = 'learn_filter_sheet_v2_';
  static const String _v1LegacyPrefix = 'learn_topic_filter_v1_';

  static String _v2Key(int userId, String learningLanguageCode) =>
      '$_v2Prefix${userId}_$learningLanguageCode';

  static String _v1LegacyKey(int userId, String learningLanguageCode) =>
      '$_v1LegacyPrefix${userId}_$learningLanguageCode';

  Future<LearnFilterSheetPrefs?> load(
      int userId, String learningLanguageCode) async {
    final prefs = await SharedPreferences.getInstance();
    final v2Raw = prefs.getString(_v2Key(userId, learningLanguageCode));
    if (v2Raw != null && v2Raw.isNotEmpty) {
      try {
        final map = jsonDecode(v2Raw) as Map<String, dynamic>;
        return LearnFilterSheetPrefs.fromJson(map);
      } catch (_) {
        return null;
      }
    }
    final v1Raw = prefs.getString(_v1LegacyKey(userId, learningLanguageCode));
    if (v1Raw != null && v1Raw.isNotEmpty) {
      try {
        final map = jsonDecode(v1Raw) as Map<String, dynamic>;
        return LearnFilterSheetPrefs.fromJson(map);
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  Future<void> save({
    required int userId,
    required String learningLanguageCode,
    required LearnFilterSheetPrefs prefs,
  }) async {
    final sp = await SharedPreferences.getInstance();
    final key = _v2Key(userId, learningLanguageCode);
    await sp.setString(key, jsonEncode(prefs.toJson()));
    await sp.remove(_v1LegacyKey(userId, learningLanguageCode));
  }
}
