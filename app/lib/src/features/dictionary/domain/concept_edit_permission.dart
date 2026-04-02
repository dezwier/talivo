import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';

/// Mirrors backend [user_can_edit_concept] / [user_can_edit_topic]: creator or topic
/// owner / shared recipient (see [Topic.createdByUserId], [Topic.userShared]).
bool userCanEditConcept(
  PairedDictionaryItem item,
  int? currentUserId,
  List<Topic> topics,
) {
  if (currentUserId == null) return false;
  if (item.userId == currentUserId) return true;

  final byId = {for (final t in topics) t.id: t};
  for (final m in item.topics) {
    final id = m['id'];
    if (id is! int) continue;
    final topic = byId[id];
    if (topic == null) continue;
    if (topic.createdByUserId == currentUserId) return true;
    if (topic.userShared == true) return true;
  }
  return false;
}

/// Why the learn-this-card action is unavailable (when not [available]).
enum LearnCardAvailability {
  available,
  noLearningLanguage,
  noLemmaForLanguage,
  alreadyLearning,
}

/// Resolves learn availability for the learning-language lemma.
LearnCardAvailability learnCardAvailability({
  required PairedDictionaryItem item,
  required int? currentUserId,
  required String? learningLanguageCode,
}) {
  if (currentUserId == null) return LearnCardAvailability.noLearningLanguage;
  final trimmed = learningLanguageCode?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return LearnCardAvailability.noLearningLanguage;
  }
  final lower = trimmed.toLowerCase();

  for (final card in item.cards) {
    if (card.languageCode.toLowerCase() != lower) continue;
    if (card.userLemmaId != null) {
      return LearnCardAvailability.alreadyLearning;
    }
    return LearnCardAvailability.available;
  }
  return LearnCardAvailability.noLemmaForLanguage;
}

/// True when the user may start a single-concept lesson for the learning language.
bool shouldOfferLearnCard({
  required PairedDictionaryItem item,
  required int? currentUserId,
  required String? learningLanguageCode,
}) {
  return learnCardAvailability(
        item: item,
        currentUserId: currentUserId,
        learningLanguageCode: learningLanguageCode,
      ) ==
      LearnCardAvailability.available;
}
