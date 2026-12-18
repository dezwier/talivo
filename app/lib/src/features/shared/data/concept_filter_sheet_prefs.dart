import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';

/// How topic deck selection is stored when the user has every deck selected.
enum ConceptTopicFilterMode { all, subset }

/// Serializable filter sheet state for one (user, learning language).
/// Used by both Learn and Cards (dictionary) filter persistence.
class ConceptFilterSheetPrefs {
  final ConceptTopicFilterMode topicMode;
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
  final Set<String> cardKinds;
  final Set<String> wordTypes;
  final Set<String> learningScriptCodes;

  const ConceptFilterSheetPrefs({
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
    required this.cardKinds,
    required this.wordTypes,
    required this.learningScriptCodes,
  });

  /// The same filter with [ids] as its deck subset.
  ConceptFilterSheetPrefs withTopicIds(Set<int> ids) => ConceptFilterSheetPrefs(
        topicMode: ConceptTopicFilterMode.subset,
        topicIds: ids,
        includeWithoutTopic: includeWithoutTopic,
        hasImages: hasImages,
        hasNoImages: hasNoImages,
        hasAudio: hasAudio,
        hasNoAudio: hasNoAudio,
        isComplete: isComplete,
        isIncomplete: isIncomplete,
        leitnerBins: leitnerBins,
        learningStatus: learningStatus,
        cardKinds: cardKinds,
        wordTypes: wordTypes,
        learningScriptCodes: learningScriptCodes,
      );

  static const _allowedStatus = kAllLearningStatuses;
  static const _allowedCardKinds = kAllCardKinds;
  static const _allowedWordTypes = kAllConceptWordTypes;

  static const int defaultMaxBinsForFilter = 20;

  Map<String, dynamic> toJson() => {
        'v': 2,
        'topic_mode':
            topicMode == ConceptTopicFilterMode.all ? 'all' : 'subset',
        if (topicMode == ConceptTopicFilterMode.subset)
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
        'card_kinds': (cardKinds.toList()..sort()),
        'word_types': (wordTypes.toList()..sort()),
        'learning_script_codes': (learningScriptCodes.toList()..sort()),
      };

  static ConceptFilterSheetPrefs? fromJson(Map<String, dynamic> json) {
    final isV2 = json['v'] == 2 || json.containsKey('has_images');
    if (isV2) {
      return _fromV2Like(json);
    }
    return _fromV1TopicOnly(json);
  }

  static ConceptFilterSheetPrefs _fromV2Like(Map<String, dynamic> json) {
    final topicModeStr =
        json['topic_mode'] as String? ?? json['mode'] as String? ?? 'all';
    final includeWT = json['include_without_topic'] as bool? ?? true;
    ConceptTopicFilterMode topicMode;
    Set<int> topicIds = {};
    if (topicModeStr == 'subset') {
      topicMode = ConceptTopicFilterMode.subset;
      final raw = json['topic_ids'] as List<dynamic>? ?? const [];
      topicIds = raw.map((e) => e as int).toSet();
    } else {
      topicMode = ConceptTopicFilterMode.all;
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

    final cardKindsRaw = json['card_kinds'] as List<dynamic>? ?? const [];
    var cardKinds = cardKindsRaw.map((e) => e as String).toSet();
    cardKinds = cardKinds.where(_allowedCardKinds.contains).toSet();
    if (cardKinds.isEmpty) {
      cardKinds = Set<String>.from(_allowedCardKinds);
    }

    // The sheets have no word-type (POS) filter: a saved one no longer applies.
    final wordTypes = Set<String>.from(_allowedWordTypes);

    final scriptsRaw =
        json['learning_script_codes'] as List<dynamic>? ?? const [];
    final scripts = scriptsRaw
        .map((e) => (e as String).toLowerCase())
        .where((s) => s.isNotEmpty)
        .toSet();

    return ConceptFilterSheetPrefs(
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
      cardKinds: cardKinds,
      wordTypes: wordTypes,
      learningScriptCodes: scripts,
    );
  }

  /// Legacy `learn_topic_filter_v1_` payload: only topic fields.
  static ConceptFilterSheetPrefs? _fromV1TopicOnly(Map<String, dynamic> json) {
    final modeStr = json['mode'] as String?;
    final includeWT = json['include_without_topic'] as bool? ?? true;
    if (modeStr == 'all') {
      return ConceptFilterSheetPrefs(
        topicMode: ConceptTopicFilterMode.all,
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
        cardKinds: Set<String>.from(_allowedCardKinds),
        wordTypes: Set<String>.from(_allowedWordTypes),
        learningScriptCodes: const {},
      );
    }
    if (modeStr == 'subset') {
      final raw = json['topic_ids'] as List<dynamic>? ?? const [];
      return ConceptFilterSheetPrefs(
        topicMode: ConceptTopicFilterMode.subset,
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
        cardKinds: Set<String>.from(_allowedCardKinds),
        wordTypes: Set<String>.from(_allowedWordTypes),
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

  /// Topic ids to send to the API.
  ///
  /// - `null` — omit `topic_ids` (no topic filter). Used when every visible
  ///   deck is selected and no-topic is on.
  /// - `[]` — `topic_ids: ""` with `include_without_topic: false` (any topic,
  ///   including ones not in the loaded list). Used when every visible deck is
  ///   selected but no-topic is off.
  /// - otherwise the selected deck ids.
  ///
  /// Sending the visible id list as a positive filter drops cards on topics
  /// that are not in that list (unfollowed catalogs, orphaned links).
  static List<int>? topicIdsForApi({
    required Set<int> selectedTopicIds,
    required Set<int> allAvailableTopicIds,
    required bool includeWithoutTopic,
  }) {
    if (isFullTopicSelection(selectedTopicIds, allAvailableTopicIds)) {
      return includeWithoutTopic ? null : const <int>[];
    }
    return selectedTopicIds.toList();
  }

  /// Visible deck ids to send as `available_topic_ids` with a selected subset.
  ///
  /// Null when the topic id list is omitted or empty, so the backend can keep
  /// cards that are not on any visible deck.
  static List<int>? availableTopicIdsForApi({
    required Set<int> selectedTopicIds,
    required Set<int> allAvailableTopicIds,
  }) {
    if (allAvailableTopicIds.isEmpty) return null;
    if (selectedTopicIds.isEmpty) return null;
    if (isFullTopicSelection(selectedTopicIds, allAvailableTopicIds)) {
      return null;
    }
    return allAvailableTopicIds.toList()..sort();
  }

  /// Build payload to persist from current controller state.
  static ConceptFilterSheetPrefs snapshot({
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
    required Set<String> cardKinds,
    required Set<String> wordTypes,
    required Set<String> learningScriptCodes,
  }) {
    final topicMode = allAvailableTopicIds.isNotEmpty &&
            isFullTopicSelection(selectedTopicIds, allAvailableTopicIds)
        ? ConceptTopicFilterMode.all
        : ConceptTopicFilterMode.subset;
    return ConceptFilterSheetPrefs(
      topicMode: topicMode,
      topicIds: topicMode == ConceptTopicFilterMode.subset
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
      cardKinds: Set<String>.from(cardKinds),
      wordTypes: Set<String>.from(wordTypes),
      learningScriptCodes: Set<String>.from(learningScriptCodes),
    );
  }
}
