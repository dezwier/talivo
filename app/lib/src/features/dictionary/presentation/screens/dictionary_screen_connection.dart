part of 'dictionary_screen.dart';

/// The connection and [DictionaryScreenState]: without one its cards are read-only, and once it is
/// back a list that suffered from it loads from the API. So does the list once a change of languages
/// that waited is sent: until then the API chose the cards for the language before.
extension _DictionaryScreenConnection on DictionaryScreenState {
  bool get _isOffline => !Provider.of<ConnectivityProvider>(context, listen: false).isOnline;

  void _onLanguageChangeSent() {
    if (_hasPerformedConceptLoad) _updateDictionaryScreenState(() => _languageChangeSent = true);
  }

  /// Called by every build, which a change of the connection, the tab or the open card all cause.
  /// Connected again, a list that needs it loads once: now, or when the tab is next shown. Not under
  /// an open card, which the API's first page may not have: once it is closed. Nor during a language
  /// switch: once that is over. Any other list stays as it is.
  void _followConnection({required bool isOnline}) {
    if (!isOnline) {
      _reloadsWhenInView = false;
    } else if (_wasOnline == false && _hasPerformedConceptLoad) {
      _reloadsWhenInView = true;
    }
    _wasOnline = isOnline;
    if (!isOnline || !(_reloadsWhenInView || _languageChangeSent)) return;
    if (!widget.isCurrentTab || _openConceptId != null || _isLanguageSwitchInProgress) return;
    final needsReload = _languageChangeSent || _controller.needsReloadAfterReconnect;
    _reloadsWhenInView = _languageChangeSent = false;
    if (!needsReload) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_controller.reloadAfterReconnect());
    });
  }
}
