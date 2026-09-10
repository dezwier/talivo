import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/utils/text_utils.dart';

class PairedDictionaryItem {
  final int conceptId;
  final int? userId; // User ID who created the concept
  final List<DictionaryCard> cards;
  final DictionaryCard? sourceCard;
  final DictionaryCard? targetCard;
  final String? imagePath1;
  final String? imageUrl; // Direct image URL from API
  final String? conceptTerm;
  final String? conceptDescription;
  final String? conceptAttribution;
  final DateTime? photoCreatedAt;
  final String? topicName;
  final int? topicId; // Topic ID for image generation (deprecated, use topics)
  final String? topicDescription; // Topic description for image generation
  final String? topicIcon; // Topic icon (emoji, deprecated, use topics)
  final List<Map<String, dynamic>>
      topics; // List of all topics with id, name, icon
  final String? wordType; // Concept POS (noun, verb, …)

  PairedDictionaryItem({
    required this.conceptId,
    this.userId,
    List<DictionaryCard>? cards,
    this.sourceCard,
    this.targetCard,
    this.imagePath1,
    this.imageUrl,
    this.conceptTerm,
    this.conceptDescription,
    this.conceptAttribution,
    this.photoCreatedAt,
    this.topicName,
    this.topicId,
    this.topicDescription,
    this.topicIcon,
    List<Map<String, dynamic>>? topics,
    this.wordType,
  })  : cards = cards ?? [],
        topics = topics ?? [];

  /// Get the first available image URL, or null if no images are available
  String? get firstImageUrl {
    return imageUrl ?? imagePath1;
  }

  /// Keep [current] when [incoming] is missing so lemma-only payloads do not
  /// blank the image. Prefer [incoming] whenever the API sends a URL so a new
  /// `?v=` cache-bust replaces a stale path.
  static String? preferIncomingImageUrl(String? current, String? incoming) {
    final next = incoming?.trim();
    if (next == null || next.isEmpty) return current;
    return next;
  }

  /// Applies lemma data from [server] while keeping concept-level fields from this item
  /// (image, topics, attribution, photo date) stable for optimistic create UX.
  PairedDictionaryItem withLemmaPayloadFrom(PairedDictionaryItem server) {
    assert(conceptId == server.conceptId);
    return PairedDictionaryItem(
      conceptId: conceptId,
      userId: userId ?? server.userId,
      cards: server.cards,
      sourceCard: server.sourceCard,
      targetCard: server.targetCard,
      imagePath1: preferIncomingImageUrl(imagePath1, server.imagePath1),
      imageUrl: preferIncomingImageUrl(imageUrl, server.imageUrl),
      conceptTerm: conceptTerm ?? server.conceptTerm,
      conceptDescription: conceptDescription ?? server.conceptDescription,
      conceptAttribution: conceptAttribution ?? server.conceptAttribution,
      photoCreatedAt: photoCreatedAt ?? server.photoCreatedAt,
      topicName: topicName ?? server.topicName,
      topicId: topicId ?? server.topicId,
      topicDescription: topicDescription ?? server.topicDescription,
      topicIcon: topicIcon ?? server.topicIcon,
      topics: topics.isNotEmpty ? topics : server.topics,
      wordType: wordType ?? server.wordType,
    );
  }

  /// Applies editable concept metadata from [source] while keeping lemmas and any
  /// local image already on this item (optimistic create / in-memory upload).
  PairedDictionaryItem mergeConceptMetadataFrom(PairedDictionaryItem source) {
    assert(conceptId == source.conceptId);
    return PairedDictionaryItem(
      conceptId: conceptId,
      userId: userId ?? source.userId,
      cards: cards,
      sourceCard: sourceCard,
      targetCard: targetCard,
      imagePath1: preferIncomingImageUrl(imagePath1, source.imagePath1),
      imageUrl: preferIncomingImageUrl(imageUrl, source.imageUrl),
      conceptTerm: source.conceptTerm ?? conceptTerm,
      conceptDescription: source.conceptDescription ?? conceptDescription,
      conceptAttribution: source.conceptAttribution,
      photoCreatedAt: source.photoCreatedAt,
      topicName: source.topicName ?? topicName,
      topicId: topicId ?? source.topicId,
      topicDescription: source.topicDescription ?? topicDescription,
      topicIcon: topicIcon ?? source.topicIcon,
      topics: source.topics.isNotEmpty ? source.topics : topics,
      wordType: source.wordType ?? wordType,
    );
  }

  /// Cached grammatical breakdown for the learning-language lemma (phrase analyzed in explanations).
  GrammarBreakdownResult? cachedGrammarBreakdownForLearningLanguage(
    String? learningLanguageCode,
  ) {
    final card = getCardByLanguage(learningLanguageCode ?? '');
    return card?.grammarBreakdown;
  }

  /// Get a lemma by language code (case-insensitive).
  DictionaryCard? getCardByLanguage(String languageCode) {
    final want = languageCode.trim().toLowerCase();
    if (want.isEmpty) return null;
    try {
      return cards.firstWhere(
        (card) => card.languageCode.trim().toLowerCase() == want,
      );
    } catch (e) {
      return null;
    }
  }

  /// Lemma for language-feature breakdown: prefer [userLangLearning], then [targetLanguageCodeFallback].
  /// If that lemma is in [userLangNative] and another lemma with a different language exists, returns
  /// that other lemma so phrase language and explanation language (native) are not the same by mistake.
  DictionaryCard? learningLemmaForGrammarBreakdown({
    required String? userLangLearning,
    required String? userLangNative,
    String? targetLanguageCodeFallback,
  }) {
    final nativeNorm = (userLangNative ?? '').trim().toLowerCase();
    final learnNorm = (userLangLearning ?? '').trim().toLowerCase();
    final fallbackNorm = (targetLanguageCodeFallback ?? '').trim().toLowerCase();

    DictionaryCard? pick(String code) {
      if (code.isEmpty) return null;
      return getCardByLanguage(code);
    }

    DictionaryCard? card = pick(learnNorm);
    card ??= pick(fallbackNorm);

    if (card != null &&
        nativeNorm.isNotEmpty &&
        card.languageCode.trim().toLowerCase() == nativeNorm) {
      for (final c in cards) {
        final cl = c.languageCode.trim().toLowerCase();
        if (cl.isNotEmpty && cl != nativeNorm) {
          return c;
        }
      }
    }
    return card;
  }

  static int? _parseConceptId(Map<String, dynamic> concept) {
    final raw = concept['concept_id'] ?? concept['id'];
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    return int.tryParse(raw.toString());
  }

  /// Coerce numeric fields so [DictionaryCard.fromJson] accepts API / JSON maps.
  static Map<String, dynamic> _normalizeLemmaJson(Map<String, dynamic> json) {
    final m = Map<String, dynamic>.from(json);
    final id = m['id'];
    if (id is num) m['id'] = id.toInt();
    final cid = m['concept_id'];
    if (cid is num) m['concept_id'] = cid.toInt();
    final hasEntryKind =
        (m['entry_kind'] as String?)?.trim().isNotEmpty == true;
    if (!hasEntryKind) {
      final nestedLemma = m['lemma'];
      if (nestedLemma is Map<String, dynamic>) {
        final nestedKind = (nestedLemma['entry_kind'] as String?)?.trim();
        if (nestedKind != null && nestedKind.isNotEmpty) {
          m['entry_kind'] = nestedKind;
        }
      }
    }
    return m;
  }

  /// Build from a learn/workout exercise concept (`learning_lemma`, `native_lemma`, …).
  /// Returns null if required data is missing or lemmas cannot be parsed.
  static PairedDictionaryItem? tryFromWorkoutConcept(
    Map<String, dynamic> concept,
  ) {
    try {
      final conceptId = _parseConceptId(concept);
      if (conceptId == null) return null;
      final learningRaw = concept['learning_lemma'];
      if (learningRaw is! Map<String, dynamic>) return null;
      final learning =
          DictionaryCard.fromJson(_normalizeLemmaJson(learningRaw));
      final cards = <DictionaryCard>[learning];
      final nativeRaw = concept['native_lemma'];
      if (nativeRaw is Map<String, dynamic>) {
        try {
          cards.add(DictionaryCard.fromJson(_normalizeLemmaJson(nativeRaw)));
        } catch (_) {
          // Native side optional if malformed.
        }
      }
      final topics = concept['topics'] != null
          ? (concept['topics'] as List<dynamic>)
              .map((t) => t as Map<String, dynamic>)
              .toList()
          : <Map<String, dynamic>>[];
      final userIdRaw = concept['user_id'];
      final userId = userIdRaw is int
          ? userIdRaw
          : userIdRaw is num
              ? userIdRaw.toInt()
              : int.tryParse(userIdRaw?.toString() ?? '');
      return PairedDictionaryItem(
        conceptId: conceptId,
        userId: userId,
        cards: cards,
        imageUrl: concept['image_url'] as String?,
        conceptTerm: concept['concept_term'] as String?,
        conceptDescription: normalizedDescriptionText(
          concept['concept_description'] as String?,
        ),
        conceptAttribution: concept['concept_attribution'] as String?,
        photoCreatedAt: concept['photo_created_at'] != null
            ? DateTime.tryParse(concept['photo_created_at'].toString())
            : null,
        topicName: concept['topic_name'] as String?,
        topicId: concept['topic_id'] is int
            ? concept['topic_id'] as int
            : int.tryParse(concept['topic_id']?.toString() ?? ''),
        topicDescription: concept['topic_description'] as String?,
        topicIcon: concept['topic_icon'] as String?,
        topics: topics,
        wordType: (concept['word_type'] as String?)?.trim(),
      );
    } catch (_) {
      return null;
    }
  }

  factory PairedDictionaryItem.fromJson(Map<String, dynamic> json) {
    // Parse lemmas list if available
    List<DictionaryCard> cardsList = [];
    if (json['lemmas'] != null) {
      final lemmasData = json['lemmas'] as List<dynamic>;
      cardsList = lemmasData
          .map((lemmaJson) =>
              DictionaryCard.fromJson(lemmaJson as Map<String, dynamic>))
          .toList();
    }
    // Fallback to 'cards' for backward compatibility
    else if (json['cards'] != null) {
      final cardsData = json['cards'] as List<dynamic>;
      cardsList = cardsData
          .map((cardJson) =>
              DictionaryCard.fromJson(cardJson as Map<String, dynamic>))
          .toList();
    }

    return PairedDictionaryItem(
      conceptId: json['concept_id'] as int,
      userId: json['user_id'] as int?,
      cards: cardsList,
      sourceCard: json['source_lemma'] != null
          ? DictionaryCard.fromJson(
              json['source_lemma'] as Map<String, dynamic>)
          : json['source_card'] != null
              ? DictionaryCard.fromJson(
                  json['source_card'] as Map<String, dynamic>)
              : null,
      targetCard: json['target_lemma'] != null
          ? DictionaryCard.fromJson(
              json['target_lemma'] as Map<String, dynamic>)
          : json['target_card'] != null
              ? DictionaryCard.fromJson(
                  json['target_card'] as Map<String, dynamic>)
              : null,
      imagePath1: json['image_path_1'] as String?,
      imageUrl: json['image_url'] as String?,
      conceptTerm: json['concept_term'] as String?,
      conceptDescription:
          normalizedDescriptionText(json['concept_description'] as String?),
      conceptAttribution: json['concept_attribution'] as String?,
      photoCreatedAt: json['photo_created_at'] != null
          ? DateTime.tryParse(json['photo_created_at'] as String)
          : null,
      topicName: json['topic_name'] as String?,
      topicId: json['topic_id'] as int?,
      topicDescription: json['topic_description'] as String?,
      topicIcon: json['topic_icon'] as String?,
      topics: json['topics'] != null
          ? (json['topics'] as List<dynamic>)
              .map((t) => t as Map<String, dynamic>)
              .toList()
          : [],
      wordType: (json['word_type'] as String?)?.trim(),
    );
  }
}
