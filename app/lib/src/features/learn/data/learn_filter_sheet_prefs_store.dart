import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs_store.dart';

typedef LearnTopicFilterMode = ConceptTopicFilterMode;
typedef LearnFilterSheetPrefs = ConceptFilterSheetPrefs;

/// Local persistence for Learn filter sheet, keyed by user id and learning language code.
class LearnFilterSheetPrefsStore {
  static final ConceptFilterSheetPrefsStore _delegate =
      ConceptFilterSheetPrefsStore(
    storageKeyPrefix: 'learn_filter_sheet_v2_',
    legacyStorageKeyPrefix: 'learn_topic_filter_v1_',
  );

  Future<LearnFilterSheetPrefs?> load(
    int userId,
    String learningLanguageCode,
  ) =>
      _delegate.load(userId, learningLanguageCode);

  Future<void> save({
    required int userId,
    required String learningLanguageCode,
    required LearnFilterSheetPrefs prefs,
  }) =>
      _delegate.save(
        userId: userId,
        learningLanguageCode: learningLanguageCode,
        prefs: prefs,
      );
}
