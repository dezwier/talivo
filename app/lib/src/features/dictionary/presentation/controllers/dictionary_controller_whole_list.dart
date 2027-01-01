part of 'dictionary_controller.dart';

/// The whole list kept on the device ([CardsListStore]), for the Cards tab without a connection.
extension DictionaryControllerWholeList on DictionaryController {
  /// The list on screen is the kept one: all cards of the subject and pair, whatever the filter and
  /// the sort, or those the search finds among them. The cards that were listed when the connection
  /// dropped stay in front.
  bool get showsKeptList => _keptItems != null;

  /// The kept list shows, the phone has no connection and no load that may replace the list is under
  /// way: nothing is asked of the API. With a connection each change asks it again.
  bool get _restsOnKeptList => showsKeptList && !_isOnline() && _keptGeneration == _listGeneration;

  /// The list on screen did not survive the time without a connection: it is the kept one, an error,
  /// or misses what a request then did not get.
  bool get needsReloadAfterReconnect =>
      showsKeptList || _stateController.errorMessage != null || _listFailedOffline;

  /// Page 1 from the API, for a changed filter. Not while the list rests on the kept one, which has
  /// no filter: the next load asks with the new one.
  void _reloadUnlessKept({required bool showLoading}) {
    if (_restsOnKeptList) return;
    unawaited(_loadUserAndDictionary(reset: true, showLoading: showLoading));
  }

  /// Connected again: page 1 from the API, for the filter, sort and search of now. What is on screen
  /// stays until it is in; the kept list also when it fails.
  Future<void> reloadAfterReconnect() => _loadUserAndDictionary(
        reset: true,
        showLoading: _stateController.pairedItems.isEmpty,
        afterReconnect: true,
      );

  /// Ends the load [generation] with the kept list as it is on screen.
  bool _settleKeptList(int generation) {
    _keptGeneration = generation;
    _stateController.setLoading(false);
    _stateController.setRefreshing(false);
    return true;
  }

  /// Ends the load [generation], which could not reach the server, with the kept list. False when
  /// none is kept or a newer load owns the list. When it [continues] the list on screen, the kept
  /// cards not listed yet come after it.
  Future<bool> _showKeptList(int generation, {bool continues = false}) async {
    final user = _authProvider.userDataKey;
    if (user == null || generation != _listGeneration) return false;
    final pair = (_sourceLanguageCode, _targetLanguageCode);
    try {
      final json = await CardsListStore.read(
        userId: user.$1,
        kind: kind,
        native: pair.$1 ?? '',
        learning: pair.$2 ?? '',
      );
      if (json == null) return false;
      final items = json.length > _parsedAtOnce ? await compute(_parseKept, json) : _parseKept(json);
      if (generation != _listGeneration || pair != (_sourceLanguageCode, _targetLanguageCode)) return false;
      _keptItems = items;
      _keptGeneration = generation;
      _showKeptItems(continues: continues);
      return true;
    } catch (error, stackTrace) {
      debugPrint('The kept Cards list cannot be shown: $error\n$stackTrace');
      return false;
    }
  }

  /// Up to this many cards are parsed at once; more of them off the UI thread.
  static const int _parsedAtOnce = 200;

  static List<PairedDictionaryItem> _parseKept(List<Map<String, dynamic>> json) =>
      json.map(PairedDictionaryItem.fromJson).toList();

  /// Shows what the search finds in [_keptItems], all of them without one: as the list, or after the
  /// cards on screen when it [continues] them.
  void _showKeptItems({bool continues = false}) {
    final items = List.of(searchCards(_keptItems!, _searchController.searchQuery));
    _isShowingCachedPage = false;
    continues ? _stateController.addItems(items) : _stateController.setItems(items);
    _stateController.setPagination(1, _stateController.pairedItems.length, false);
    _stateController.setLoading(false);
    _stateController.setRefreshing(false);
    _stateController.setErrorMessage(null);
  }

  /// Fetches every card of this subject and pair and keeps them, when what is kept is due. Called
  /// after a list load from the API and some time after the last change of a card, in the background:
  /// the tab shows nothing of it. Never throws.
  ///
  /// Not while the kept list shows: the server cannot be reached. What was kept stays, and stays due,
  /// when a page fails or when the user, the pair or a card changes meanwhile.
  Future<void> keepWholeList() async {
    final user = _authProvider.userDataKey;
    final native = (_sourceLanguageCode ?? '').trim();
    final learning = (_targetLanguageCode ?? '').trim();
    if (showsKeptList || _wholeListRun != null || user == null || native.isEmpty || learning.isEmpty) return;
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
