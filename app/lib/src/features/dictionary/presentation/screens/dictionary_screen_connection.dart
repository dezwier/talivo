part of 'dictionary_screen.dart';

/// The connection and [DictionaryScreenState]: without one its cards are read-only, and once it is
/// back a list that suffered from it loads from the API.
extension _DictionaryScreenConnection on DictionaryScreenState {
  bool get _isOffline => !Provider.of<ConnectivityProvider>(context, listen: false).isOnline;

  /// Called by every build, which a change of the connection, the tab or the open card all cause.
  /// Connected again, a list that needs it loads once: now, or when the tab is next shown. Not under
  /// an open card, which the API's first page may not have: once it is closed. Any other list stays
  /// as it is.
  void _followConnection({required bool isOnline}) {
    if (!isOnline) {
      _reloadsWhenInView = false;
    } else if (_wasOnline == false && _hasPerformedConceptLoad) {
      _reloadsWhenInView = true;
    }
    _wasOnline = isOnline;
    if (!_reloadsWhenInView || !widget.isCurrentTab || _openConceptId != null) return;
    _reloadsWhenInView = false;
    if (!_controller.needsReloadAfterReconnect) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_controller.reloadAfterReconnect());
    });
  }
}
