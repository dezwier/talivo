part of 'learn_screen.dart';

extension _LearnScreenRefreshCoordinator on _LearnScreenState {
  void _onControllerChanged() {
    if (mounted) {
      _mutateState(() {});
    }
  }

  void _onUserCardsDataRefresh() {
    if (!mounted) return;
    if (_controller.currentUser == null) return;
    unawaited(_handleRefresh());
  }

  Future<void> _handleRefresh() async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      _mutateState(() => _lessonStartSnapshotOverride = null);
    }
    // Get current widget settings if available, otherwise use controller's current state
    // Refresh uses current filter state (including Leitner bins and learning status)
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    // Also refresh Leitner distribution when refreshing (with current filters)
    await _loadLeitnerDistribution();
  }

  Future<void> _handleConfigUpdated() async {
    if (_lessonStartSnapshotOverride != null && mounted) {
      _mutateState(() => _lessonStartSnapshotOverride = null);
    }
    // Reload user data from SharedPreferences to get updated Leitner config
    await _controller.refreshUser();
    // Refresh Leitner distribution with new config
    await _loadLeitnerDistribution();
    // Refresh lesson counts and next lesson (due cards count may have changed after SRS recomputation)
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    // Trigger UI update
    if (mounted) {
      _mutateState(() {});
    }
  }

  Future<void> _afterShellSharedFilterApplyLearn() async {
    if (_getCurrentWidgetSettings != null) {
      final settings = _getCurrentWidgetSettings!();
      await _controller.refresh(
        cardsToLearn: settings['cardsToLearn'] as int,
        cardMode: settings['cardMode'] as String,
      );
    } else {
      await _controller.refresh();
    }
    await _loadLeitnerDistribution();
  }

  void _handleSearchQueryChanged(String query) {
    _controller.setSearchQuery(query);
    _searchLeitnerDebounceTimer?.cancel();

    if (query.trim().isEmpty) {
      unawaited(_loadLeitnerDistribution());
      return;
    }

    _searchLeitnerDebounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      unawaited(_loadLeitnerDistribution());
    });
  }
}
