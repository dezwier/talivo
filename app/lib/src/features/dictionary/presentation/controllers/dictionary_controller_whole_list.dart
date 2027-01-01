part of 'dictionary_controller.dart';

/// The whole list kept on the device ([CardsListStore]), for the Cards tab without a connection.
extension DictionaryControllerWholeList on DictionaryController {
  /// Fetches every card of this subject and pair and keeps them, when what is kept is due. Called
  /// after a list load from the API and some time after the last change of a card, in the background:
  /// the tab shows nothing of it. Never throws.
  ///
  /// What was kept stays, and stays due, when a page fails or when the user, the pair or a card
  /// changes meanwhile.
  Future<void> keepWholeList() async {
    final user = _authProvider.userDataKey;
    final native = (_sourceLanguageCode ?? '').trim();
    final learning = (_targetLanguageCode ?? '').trim();
    if (_wholeListRun != null || user == null || native.isEmpty || learning.isEmpty) return;
    final run = _wholeListRun = Object();
    final (userId, _) = user;
    try {
      if (!await CardsListStore.isDue(userId: userId, kind: kind, native: native, learning: learning)) return;

      final startedAt = DateTime.now();
      final changes = CardsListStore.changes.value;
      bool stillWanted() =>
          identical(_wholeListRun, run) &&
          _authProvider.userDataKey == user &&
          CardsListStore.changes.value == changes;
      final items = await _dictionaryService.wholeList(
        userId: userId,
        kind: kind,
        visibleLanguageCodes: {native, learning}.toList(),
        stillWanted: stillWanted,
      );
      await CardsListStore.write(
        userId: userId,
        kind: kind,
        native: native,
        learning: learning,
        items: items,
        now: startedAt,
        unless: () => !stillWanted(),
      );
    } catch (error) {
      debugPrint('The whole Cards list was not kept: $error');
    } finally {
      if (identical(_wholeListRun, run)) _wholeListRun = null;
    }
  }
}
