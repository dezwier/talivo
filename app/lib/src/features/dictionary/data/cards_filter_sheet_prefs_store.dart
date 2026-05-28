import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs_store.dart';

/// Local persistence for Cards (dictionary) filter sheet, per user and learning language.
class CardsFilterSheetPrefsStore {
  static final ConceptFilterSheetPrefsStore _delegate =
      ConceptFilterSheetPrefsStore.forScope(
    ConceptFilterSheetPrefsScope.cards,
  );

  Future<ConceptFilterSheetPrefs?> load(
    int userId,
    String learningLanguageCode,
  ) =>
      _delegate.load(userId, learningLanguageCode);

  Future<void> save({
    required int userId,
    required String learningLanguageCode,
    required ConceptFilterSheetPrefs prefs,
  }) =>
      _delegate.save(
        userId: userId,
        learningLanguageCode: learningLanguageCode,
        prefs: prefs,
      );
}
