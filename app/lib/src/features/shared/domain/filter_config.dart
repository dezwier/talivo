/// Filter configuration for concept queries.
///
/// This config groups all filter parameters used across dictionary,
/// lesson generation, and statistics endpoints.
class FilterConfig {
  final int? userId;
  final String?
      visibleLanguages; // Comma-separated list of visible language codes
  final String?
      topicIds; // Comma-separated list of topic IDs, or "" for none selected
  /// Visible filter-sheet deck ids. Sent with a selected [topicIds] subset so
  /// cards on topics outside that list stay included.
  final String? availableTopicIds;
  final bool
      includeWithoutTopic; // Include concepts without a topic (topic_id is null)
  final int?
      hasImages; // 1 = include only concepts with images, 0 = include only concepts without images, null = include all
  final int?
      hasAudio; // 1 = include only concepts with audio, 0 = include only concepts without audio, null = include all
  final int?
      isComplete; // 1 = include only complete concepts, 0 = include only incomplete concepts, null = include all
  final String?
      search; // Optional search query for concept.term and default lemma script text
  final String?
      leitnerBins; // Comma-separated list of bin numbers (e.g., "0,1,2,3"), or null if all bins selected
  final String?
      learningStatus; // Comma-separated list (e.g., "new,due,practiced,graduated"), or null if all statuses selected
  final String?
      cardKinds; // Comma-separated list (e.g., "words,sentences"), or null if all kinds selected
  final String?
      wordTypes; // Comma-separated POS list (e.g., "noun,verb"), or null if all selected
  final List<String>?
      learningScriptCodes; // Optional list of script codes for lesson/script-level filters
  /// When true, restrict to concepts owned by userId (for generation: only cards you own).
  final bool? onlyOwnConcepts;

  const FilterConfig({
    this.userId,
    this.visibleLanguages,
    this.topicIds,
    this.availableTopicIds,
    this.includeWithoutTopic = true,
    this.hasImages,
    this.hasAudio,
    this.isComplete,
    this.search,
    this.leitnerBins,
    this.learningStatus,
    this.cardKinds,
    this.wordTypes,
    this.learningScriptCodes,
    this.onlyOwnConcepts,
  });

  /// Create FilterConfig from JSON
  factory FilterConfig.fromJson(Map<String, dynamic> json) {
    return FilterConfig(
      userId: json['user_id'] as int?,
      visibleLanguages: json['visible_languages'] as String?,
      topicIds: json['topic_ids'] as String?,
      availableTopicIds: json['available_topic_ids'] as String?,
      includeWithoutTopic: json['include_without_topic'] as bool? ?? true,
      hasImages: json['has_images'] as int?,
      hasAudio: json['has_audio'] as int?,
      isComplete: json['is_complete'] as int?,
      search: json['search'] as String?,
      leitnerBins: json['leitner_bins'] as String?,
      learningStatus: json['learning_status'] as String?,
      cardKinds: json['card_kinds'] as String?,
      wordTypes: json['word_types'] as String?,
      learningScriptCodes: (json['learning_script_codes'] as List<dynamic>?)
          ?.map((e) => e.toString())
          .toList(),
      onlyOwnConcepts: json['only_own_concepts'] as bool?,
    );
  }

  /// Convert FilterConfig to JSON
  Map<String, dynamic> toJson() {
    final Map<String, dynamic> json = {};
    if (userId != null) json['user_id'] = userId;
    if (visibleLanguages != null) json['visible_languages'] = visibleLanguages;
    // Only include topic_ids when set (null = no topic filter for stats/other endpoints; "" or "1,2,3" = dictionary filter)
    if (topicIds != null) json['topic_ids'] = topicIds;
    if (availableTopicIds != null) {
      json['available_topic_ids'] = availableTopicIds;
    }
    json['include_without_topic'] = includeWithoutTopic;
    if (hasImages != null) json['has_images'] = hasImages;
    if (hasAudio != null) json['has_audio'] = hasAudio;
    if (isComplete != null) json['is_complete'] = isComplete;
    if (search != null) json['search'] = search;
    if (leitnerBins != null) json['leitner_bins'] = leitnerBins;
    if (learningStatus != null) json['learning_status'] = learningStatus;
    if (cardKinds != null) json['card_kinds'] = cardKinds;
    if (wordTypes != null) json['word_types'] = wordTypes;
    if (learningScriptCodes != null) {
      json['learning_script_codes'] = learningScriptCodes;
    }
    if (onlyOwnConcepts != null) json['only_own_concepts'] = onlyOwnConcepts;
    return json;
  }

  /// Create a copy of FilterConfig with updated fields
  FilterConfig copyWith({
    int? userId,
    String? visibleLanguages,
    String? topicIds,
    String? availableTopicIds,
    bool? includeWithoutTopic,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? search,
    String? leitnerBins,
    String? learningStatus,
    String? cardKinds,
    String? wordTypes,
    List<String>? learningScriptCodes,
    bool? onlyOwnConcepts,
  }) {
    return FilterConfig(
      userId: userId ?? this.userId,
      visibleLanguages: visibleLanguages ?? this.visibleLanguages,
      topicIds: topicIds ?? this.topicIds,
      availableTopicIds: availableTopicIds ?? this.availableTopicIds,
      includeWithoutTopic: includeWithoutTopic ?? this.includeWithoutTopic,
      hasImages: hasImages ?? this.hasImages,
      hasAudio: hasAudio ?? this.hasAudio,
      isComplete: isComplete ?? this.isComplete,
      search: search ?? this.search,
      leitnerBins: leitnerBins ?? this.leitnerBins,
      learningStatus: learningStatus ?? this.learningStatus,
      cardKinds: cardKinds ?? this.cardKinds,
      wordTypes: wordTypes ?? this.wordTypes,
      learningScriptCodes: learningScriptCodes ?? this.learningScriptCodes,
      onlyOwnConcepts: onlyOwnConcepts ?? this.onlyOwnConcepts,
    );
  }
}
