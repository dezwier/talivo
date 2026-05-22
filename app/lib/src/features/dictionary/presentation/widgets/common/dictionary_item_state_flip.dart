part of 'dictionary_item.dart';

extension _DictionaryItemStateFlip on _DictionaryItemWidgetState {
  void _tearDownKeyboardConnection() {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod('TextInput.hide');
  }

  /// True when the Y rotation shows the physical back face (input lives on front).
  bool _isBackFaceVisibleForAngle(double rawAngle) {
    final angle = _normalizedSignedAngle(rawAngle);
    final normalizedAngle = _normalizedAngle(angle);
    return normalizedAngle > (math.pi / 2) &&
        normalizedAngle < (3 * math.pi / 2);
  }

  void _reportPhysicalBackFaceVisibleEdges(double rawAngle) {
    final visibleNow = _isBackFaceVisibleForAngle(rawAngle);
    if (visibleNow == _reportedPhysicalBackFaceVisible) return;
    final wasVisible = _reportedPhysicalBackFaceVisible;
    _reportedPhysicalBackFaceVisible = visibleNow;

    if (widget.dismissKeyboardOnInteraction && visibleNow && !wasVisible) {
      _tearDownKeyboardConnection();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        SystemChannels.textInput.invokeMethod('TextInput.hide');
      });
    }

    if (visibleNow &&
        !wasVisible &&
        widget.useHubScrollableFaces &&
        widget.flashcardFacePair.useExplanationBackLayout) {
      _scheduleAsymmetricMeasure();
    }
    if (!visibleNow && wasVisible && _asymCardExpanded) {
      _mutateDictionaryItemState(() => _asymCardExpanded = false);
    }

    final cb = widget.onPhysicalBackFaceVisibleChanged;
    if (cb != null) {
      final arg = visibleNow;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        cb(arg);
      });
    }
  }

  void _onFlipAngleTick() {
    if (!mounted) return;
    _reportPhysicalBackFaceVisibleEdges(_rotationAngle);
    _mutateDictionaryItemState(() {});
  }

  void _springSnapTo(
    double targetAngle, {
    double initialAngularVelocity = 0,
  }) {
    // Softer spring: slower flip for tap, swipe release, and cancel (was ~700ms).
    const spring = SpringDescription(
      mass: 1.5,
      stiffness: 100,
      damping: 12,
    );
    final simulation = SpringSimulation(
      spring,
      _rotationAngle,
      targetAngle,
      initialAngularVelocity,
    );
    _flipController.animateWith(simulation);
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _flipController.stop();
    _lastTapTargetAngle =
        (_rotationAngle / _DictionaryItemWidgetState._halfTurnRadians).roundToDouble() * _DictionaryItemWidgetState._halfTurnRadians;
    _isDraggingHorizontally = true;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final width = _cardWidth <= 0 ? 1 : _cardWidth;
    final dx = details.primaryDelta ?? 0;
    if (dx == 0) return;
    // Unbounded: keep rotating as long as the user keeps swiping.
    final deltaAngle = -((dx / width) * _DictionaryItemWidgetState._swipeSensitivity) * _DictionaryItemWidgetState._halfTurnRadians;
    _flipController.value = _rotationAngle + deltaAngle;
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    _isDraggingHorizontally = false;
    final width = _cardWidth <= 0 ? 1 : _cardWidth;
    final vx = details.velocity.pixelsPerSecond.dx;
    final flingAngleOffset = vx.abs() > 700 ? (-(vx / width) * 0.18) : 0.0;
    final projected = _rotationAngle + flingAngleOffset;
    final target =
        (projected / _DictionaryItemWidgetState._halfTurnRadians).roundToDouble() * _DictionaryItemWidgetState._halfTurnRadians;
    _lastTapTargetAngle = target;
    const flingScale = 0.52;
    final initialAngularVelocity =
        -((vx / width) * _DictionaryItemWidgetState._swipeSensitivity) * _DictionaryItemWidgetState._halfTurnRadians * flingScale;
    _springSnapTo(
      target,
      initialAngularVelocity: initialAngularVelocity,
    );
  }

  void _onHorizontalDragCancel() {
    _isDraggingHorizontally = false;
    final target =
        (_rotationAngle / _DictionaryItemWidgetState._halfTurnRadians).roundToDouble() * _DictionaryItemWidgetState._halfTurnRadians;
    _lastTapTargetAngle = target;
    _springSnapTo(target);
  }

  double _normalizedAngle(double angle) {
    final normalized = angle % _DictionaryItemWidgetState._fullTurnRadians;
    return normalized < 0 ? normalized + _DictionaryItemWidgetState._fullTurnRadians : normalized;
  }

  double _normalizedSignedAngle(double angle) {
    final normalized = _normalizedAngle(angle);
    if (normalized > math.pi) return normalized - _DictionaryItemWidgetState._fullTurnRadians;
    return normalized;
  }

  void _flipByOneFace({required bool turnLeft}) {
    // Advance by exactly one half-turn from the latest snapped/queued step.
    // This avoids floating-point dead spots where target == current angle.
    final baseAngle =
        _flipController.isAnimating ? _lastTapTargetAngle : _rotationAngle;
    final snappedBase =
        (baseAngle / _DictionaryItemWidgetState._halfTurnRadians).roundToDouble() * _DictionaryItemWidgetState._halfTurnRadians;
    final target = turnLeft
        ? (snappedBase + _DictionaryItemWidgetState._halfTurnRadians)
        : (snappedBase - _DictionaryItemWidgetState._halfTurnRadians);
    _lastTapTargetAngle = target;
    _springSnapTo(target);
  }
}
