import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

/// Input for optimistic create before lemmas exist.
class PendingCardSnapshot {
  final int conceptId;
  final int? userId;
  final String conceptTerm;
  final String? conceptDescription;
  final String? conceptAttribution;
  final DateTime? photoCreatedAt;
  final List<Map<String, dynamic>> topics;
  final List<String> languagesToShow;
  final DateTime touchedAt;

  PendingCardSnapshot({
    required this.conceptId,
    this.userId,
    required this.conceptTerm,
    this.conceptDescription,
    this.conceptAttribution,
    this.photoCreatedAt,
    List<Map<String, dynamic>>? topics,
    required this.languagesToShow,
    DateTime? touchedAt,
  })  : topics = topics ?? [],
        touchedAt = touchedAt ?? DateTime.now();
}

/// Stable concept-level fields for a dictionary card (image, topics, date).
/// Latched in [DictionaryItemWidget] so lemma refresh does not reload chrome.
class DictionaryConceptChrome {
  final int conceptId;
  final int? userId;
  final String? imageAssetPath;
  final String? conceptTerm;
  final String? conceptDescription;
  final String? conceptAttribution;
  final DateTime? photoCreatedAt;
  final List<Map<String, dynamic>> topics;

  const DictionaryConceptChrome({
    required this.conceptId,
    this.userId,
    this.imageAssetPath,
    this.conceptTerm,
    this.conceptDescription,
    this.conceptAttribution,
    this.photoCreatedAt,
    List<Map<String, dynamic>>? topics,
  }) : topics = topics ?? const [];

  static String assetPathForConcept(int conceptId) => '/assets/$conceptId.jpg';

  factory DictionaryConceptChrome.fromSnapshot(
    PendingCardSnapshot snapshot, {
    bool hasLocalImage = false,
  }) {
    final assetPath = assetPathForConcept(snapshot.conceptId);
    final showImage = hasLocalImage ||
        ConceptImageCache.getMemoryImageBytes(assetPath) != null;
    return DictionaryConceptChrome(
      conceptId: snapshot.conceptId,
      userId: snapshot.userId,
      imageAssetPath: showImage ? assetPath : null,
      conceptTerm: snapshot.conceptTerm,
      conceptDescription: snapshot.conceptDescription,
      conceptAttribution: snapshot.conceptAttribution,
      photoCreatedAt: snapshot.photoCreatedAt,
      topics: snapshot.topics,
    );
  }

  factory DictionaryConceptChrome.fromItem(PairedDictionaryItem item) {
    final existingPath = item.imagePath1 ?? item.imageUrl;
    final assetPath = existingPath != null && existingPath.trim().isNotEmpty
        ? (existingPath.startsWith('/assets/')
            ? existingPath
            : assetPathForConcept(item.conceptId))
        : (ConceptImageCache.getMemoryImageBytes(
                  assetPathForConcept(item.conceptId),
                ) !=
                null
            ? assetPathForConcept(item.conceptId)
            : null);
    return DictionaryConceptChrome(
      conceptId: item.conceptId,
      userId: item.userId,
      imageAssetPath: assetPath,
      conceptTerm: item.conceptTerm,
      conceptDescription: item.conceptDescription,
      conceptAttribution: item.conceptAttribution,
      photoCreatedAt: item.photoCreatedAt,
      topics: item.topics,
    );
  }

  PairedDictionaryItem toPairedItem({List<DictionaryCard>? cards}) {
    final path = imageAssetPath;
    return PairedDictionaryItem(
      conceptId: conceptId,
      userId: userId,
      cards: cards ?? const [],
      imagePath1: path,
      imageUrl: path,
      conceptTerm: conceptTerm,
      conceptDescription: conceptDescription,
      conceptAttribution: conceptAttribution,
      photoCreatedAt: photoCreatedAt,
      topics: topics,
    );
  }
}
