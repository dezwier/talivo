part of 'dictionary_controller.dart';

/// A user's data and a language pair: whose whole list is fetched or kept.
typedef _WholeListKey = ({(int, int) user, String native, String learning});

/// The whole list kept on the device ([CardsListStore]), for the Cards tab without a connection.
extension DictionaryControllerWholeList on DictionaryController {
  static const Duration _maxAge = Duration(hours: 24);

  _WholeListKey? get _wholeListKey {
    final user = _authProvider.userDataKey;
    final native = (_sourceLanguageCode ?? '').trim();
    final learning = (_targetLanguageCode ?? '').trim();
    if (user == null || native.isEmpty || learning.isEmpty) return null;
    return (user: user, native: native, learning: learning);
  }

  /// Fetches every card of this subject and pair and keeps them, at most once a day. Called after a
  /// list load from the API, in the background: the tab shows nothing of it. Never throws.
  ///
  /// What was kept stays when a page fails, and when the user, the pair or a card changes meanwhile:
  /// the next list load tries again.
  Future<void> keepWholeList() async {
    final key = _wholeListKey;
    if (key == null || key == _wholeListFetching || _isWholeListFresh(key)) return;
    _wholeListFetching = key;
    final (userId, _) = key.user;
    try {
      final fetchedAt = await CardsListStore.fetchedAt(
          userId: userId, kind: kind, native: key.native, learning: key.learning);
      _wholeListFetched = fetchedAt == null ? null : (key, fetchedAt);
      if (_isWholeListFresh(key)) return;

      final changes = ApiResponseCache.instance.dictionaryChanges;
      bool stillWanted() =>
          _wholeListFetching == key &&
          _wholeListKey == key &&
          ApiResponseCache.instance.dictionaryChanges == changes;
      final items = await _dictionaryService.wholeList(
        userId: userId,
        kind: kind,
        visibleLanguageCodes: {key.native, key.learning}.toList(),
        stillWanted: stillWanted,
      );
      if (!stillWanted()) return;
      await CardsListStore.write(
          userId: userId, kind: kind, native: key.native, learning: key.learning, items: items);
    } catch (error) {
      debugPrint('The whole Cards list was not kept: $error');
    } finally {
      if (_wholeListFetching == key) _wholeListFetching = null;
    }
  }

  /// Known without reading the file, which is large and would be read on every list load.
  bool _isWholeListFresh(_WholeListKey key) => switch (_wholeListFetched) {
        (final of, final at) => of == key && DateTime.now().difference(at) < _maxAge,
        null => false,
      };
}
