part of 'create_concept_section.dart';

extension _CreateConceptSectionSlotCoordinator on _CreateConceptSectionState {
  void _onSlotContentChanged() {
    if (mounted) {
      _mutateCreateSectionState(() {});
      _updateCreateDrawerState();
    }
  }

  void _updateCreateDrawerState() {
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    int incomplete = 0;
    final n = _controller.slotCount;
    for (var i = 0; i < n && i < _slotControllers.length; i++) {
      if (_slotControllers[i].term.text.trim().isEmpty ||
          _controller.getSlotImage(i) == null) {
        incomplete++;
      }
    }
    final canCreate = _controller.isLoggedIn &&
        !_controller.isCreatingConcept &&
        n > 0 &&
        incomplete == 0;
    _createDrawerState.value = CreateDrawerState(
      incompleteCount: incomplete,
      canCreate: canCreate,
      isOnline: isOnline,
    );
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final n = _controller.slotCount;
    while (_slotControllers.length < n) {
      final sc = _SlotControllers();
      if (_slotControllers.isEmpty) {
        sc.termFocusNode.canRequestFocus = false;
        sc.termFocusNode.addListener(_onFirstSlotFocusChanged);
      }
      sc.term.addListener(_onSlotContentChanged);
      _slotControllers.add(sc);
    }
    while (_slotControllers.length > n) {
      _slotControllers.removeLast().dispose();
    }
    _mutateCreateSectionState(() {});
    _updateCreateDrawerState();
  }
}
