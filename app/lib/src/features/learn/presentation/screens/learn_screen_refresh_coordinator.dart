part of 'learn_screen.dart';

extension _LearnScreenRefreshCoordinator on _LearnScreenState {
  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onUserCardsDataRefresh() {
    if (!mounted) return;
    if (_controller.currentUser == null) return;
    unawaited(_handleRefresh());
  }
}
