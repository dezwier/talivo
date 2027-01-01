part of 'dictionary_screen.dart';

/// The connection and [DictionaryScreenState]: without one its cards are read-only, and once it is
/// back the list loads from the API.
extension _DictionaryScreenConnection on DictionaryScreenState {
  bool get _isOffline => !Provider.of<ConnectivityProvider>(context, listen: false).isOnline;

  /// Called by every build, which a change of the connection, the tab or the open card all cause.
  /// Connected again, the list loads once: now, or when the tab is next shown. Not under an open
  /// card, which the API's first page may not have: once it is closed.
  void _followConnection({required bool isOnline}) {
    if (!isOnline) {
      _reloadsWhenInView = false;
    } else if (_wasOnline == false && _hasPerformedConceptLoad) {
      _reloadsWhenInView = true;
    }
    _wasOnline = isOnline;
    if (!_reloadsWhenInView || !widget.isCurrentTab || _openConceptId != null) return;
    _reloadsWhenInView = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_controller.reloadAfterReconnect());
    });
  }
}
