import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Input for optimistic create before lemmas exist.
class PendingCardSnapshot {
  final int conceptId;
  final int? userId;

  /// The list the card shows in; a sentence when not said, as the API takes it.
  final CardKind kind;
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
    this.kind = CardKind.sentences,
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
  final String? wordType;
  final CardKind kind;

  const DictionaryConceptChrome({
    required this.conceptId,
    this.userId,
    this.imageAssetPath,
    this.conceptTerm,
    this.conceptDescription,
    this.conceptAttribution,
    this.photoCreatedAt,
    List<Map<String, dynamic>>? topics,
    this.wordType,
    this.kind = CardKind.sentences,
  }) : topics = topics ?? const [];

  factory DictionaryConceptChrome.fromSnapshot(
    PendingCardSnapshot snapshot, {
    bool hasLocalImage = false,
  }) {
    return DictionaryConceptChrome(
      conceptId: snapshot.conceptId,
      userId: snapshot.userId,
      imageAssetPath: null,
      conceptTerm: snapshot.conceptTerm,
      conceptDescription: snapshot.conceptDescription,
      conceptAttribution: snapshot.conceptAttribution,
      photoCreatedAt: snapshot.photoCreatedAt,
      topics: snapshot.topics,
      kind: snapshot.kind,
    );
  }

  factory DictionaryConceptChrome.fromItem(PairedDictionaryItem item) {
    final existingPath = (item.imagePath1 ?? item.imageUrl)?.trim() ?? '';
    final assetPath = existingPath.isNotEmpty ? existingPath : null;
    return DictionaryConceptChrome(
      conceptId: item.conceptId,
      userId: item.userId,
      imageAssetPath: assetPath,
      conceptTerm: item.conceptTerm,
      conceptDescription: item.conceptDescription,
      conceptAttribution: item.conceptAttribution,
      photoCreatedAt: item.photoCreatedAt,
      topics: item.topics,
      wordType: item.wordType,
      kind: item.kind,
    );
  }

  /// Same-concept refresh: keep the local image if the incoming path is empty,
  /// and keep POS when the payload omits it (lemma-only updates).
  DictionaryConceptChrome latchedWith(DictionaryConceptChrome fresh) {
    return DictionaryConceptChrome(
      conceptId: conceptId,
      userId: userId ?? fresh.userId,
      imageAssetPath: PairedDictionaryItem.preferIncomingImageUrl(
        imageAssetPath,
        fresh.imageAssetPath,
      ),
      conceptTerm: fresh.conceptTerm ?? conceptTerm,
      conceptDescription: fresh.conceptDescription ?? conceptDescription,
      conceptAttribution: fresh.conceptAttribution,
      photoCreatedAt: fresh.photoCreatedAt,
      topics: fresh.topics.isNotEmpty ? fresh.topics : topics,
      wordType: fresh.wordType ?? wordType,
      kind: fresh.kind,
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
      wordType: wordType,
      kind: kind,
    );
  }
}
