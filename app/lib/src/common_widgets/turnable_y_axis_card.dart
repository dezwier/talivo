import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Y-axis 3D flip shell aligned with dictionary cards ([DictionaryItemWidget]).
///
/// Tap left/right half to flip direction; horizontal drag rotates and snaps.
class TurnableYAxisCard extends StatefulWidget {
  const TurnableYAxisCard({
    super.key,
    required this.front,
    required this.back,
    this.borderRadius = 16,
    this.outerPadding = const EdgeInsets.symmetric(vertical: 8.0),
    this.resetIdentity,
    this.fixedFaceHeight,
  });

  final Widget front;
  final Widget back;
  final double borderRadius;
  final EdgeInsets outerPadding;

  /// When this value changes, the flip angle resets (e.g. concept id).
  final Object? resetIdentity;

  /// When set, both faces use this tight height (e.g. grid cell); skips dynamic height equalization.
  final double? fixedFaceHeight;

  @override
  State<TurnableYAxisCard> createState() => _TurnableYAxisCardState();
}

class _TurnableYAxisCardState extends State<TurnableYAxisCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController;
  double _cardWidth = 1;
  double? _lastMeasuredFaceWidth;
  double? _frontFaceHeight;
  double? _backFaceHeight;
  double? _equalizedFaceHeight;
  bool _measurementQueued = false;
  final GlobalKey _frontFaceMeasureKey = GlobalKey();
  final GlobalKey _backFaceMeasureKey = GlobalKey();
  bool _isDraggingHorizontally = false;
  double _lastTapTargetAngle = 0;

  static const double _halfTurnRadians = math.pi;
  static const double _fullTurnRadians = 2 * math.pi;
  static const double _swipeSensitivity = 2;
  static const SpringDescription _flipSpring = SpringDescription(
    mass: 1.5,
    stiffness: 100,
    damping: 12,
  );

  double get _rotationAngle => _flipController.value;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController.unbounded(
      vsync: this,
      value: 0,
      duration: const Duration(milliseconds: 260),
    )..addListener(() {
        if (mounted) setState(() {});
      });
  }

  @override
  void didUpdateWidget(covariant TurnableYAxisCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.resetIdentity != oldWidget.resetIdentity) {
      _flipController.value = 0;
      _lastTapTargetAngle = 0;
      _invalidateFaceHeightMeasurement();
    }
    if (oldWidget.borderRadius != widget.borderRadius ||
        oldWidget.fixedFaceHeight != widget.fixedFaceHeight) {
      _invalidateFaceHeightMeasurement();
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  void _springSnapTo(
    double targetAngle, {
    double initialAngularVelocity = 0,
  }) {
    final simulation = SpringSimulation(
      _flipSpring,
      _rotationAngle,
      targetAngle,
      initialAngularVelocity,
    );
    _flipController.animateWith(simulation);
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _flipController.stop();
    _lastTapTargetAngle =
        (_rotationAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    _isDraggingHorizontally = true;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final width = _cardWidth <= 0 ? 1 : _cardWidth;
    final dx = details.primaryDelta ?? 0;
    if (dx == 0) return;
    final deltaAngle = -((dx / width) * _swipeSensitivity) * _halfTurnRadians;
    _flipController.value = _rotationAngle + deltaAngle;
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    _isDraggingHorizontally = false;
    final width = _cardWidth <= 0 ? 1 : _cardWidth;
    final vx = details.velocity.pixelsPerSecond.dx;
    final flingAngleOffset = vx.abs() > 700 ? (-(vx / width) * 0.18) : 0.0;
    final projected = _rotationAngle + flingAngleOffset;
    final target =
        (projected / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    _lastTapTargetAngle = target;
    const flingScale = 0.52;
    final initialAngularVelocity =
        -((vx / width) * _swipeSensitivity) * _halfTurnRadians * flingScale;
    _springSnapTo(
      target,
      initialAngularVelocity: initialAngularVelocity,
    );
  }

  void _onHorizontalDragCancel() {
    _isDraggingHorizontally = false;
    final target =
        (_rotationAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    _lastTapTargetAngle = target;
    _springSnapTo(target);
  }

  void _invalidateFaceHeightMeasurement() {
    _frontFaceHeight = null;
    _backFaceHeight = null;
    _equalizedFaceHeight = null;
  }

  void _scheduleFaceHeightMeasurement() {
    if (_measurementQueued) return;
    _measurementQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementQueued = false;
      if (!mounted) return;
      final frontContext = _frontFaceMeasureKey.currentContext;
      final backContext = _backFaceMeasureKey.currentContext;
      if (frontContext == null || backContext == null) return;
      final frontBox = frontContext.findRenderObject() as RenderBox?;
      final backBox = backContext.findRenderObject() as RenderBox?;
      if (frontBox == null || backBox == null) return;
      final measuredFront = frontBox.size.height;
      final measuredBack = backBox.size.height;
      if (measuredFront <= 0 || measuredBack <= 0) return;
      final measuredMax = math.max(measuredFront, measuredBack);
      const tolerance = 0.5;
      final changed = _frontFaceHeight == null ||
          _backFaceHeight == null ||
          _equalizedFaceHeight == null ||
          (measuredFront - _frontFaceHeight!).abs() > tolerance ||
          (measuredBack - _backFaceHeight!).abs() > tolerance ||
          (measuredMax - _equalizedFaceHeight!).abs() > tolerance;
      if (!changed) return;
      setState(() {
        _frontFaceHeight = measuredFront;
        _backFaceHeight = measuredBack;
        _equalizedFaceHeight = measuredMax;
      });
    });
  }

  double _normalizedAngle(double angle) {
    final normalized = angle % _fullTurnRadians;
    return normalized < 0 ? normalized + _fullTurnRadians : normalized;
  }

  double _normalizedSignedAngle(double angle) {
    final normalized = _normalizedAngle(angle);
    if (normalized > math.pi) return normalized - _fullTurnRadians;
    return normalized;
  }

  void _flipByOneFace({required bool turnLeft}) {
    final baseAngle =
        _flipController.isAnimating ? _lastTapTargetAngle : _rotationAngle;
    final snappedBase =
        (baseAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    final target = turnLeft
        ? (snappedBase + _halfTurnRadians)
        : (snappedBase - _halfTurnRadians);
    _lastTapTargetAngle = target;
    _springSnapTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.borderRadius;
    final cardContent = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
          _cardWidth = constraints.maxWidth;
        }
        final measurementWidth =
            constraints.maxWidth.isFinite && constraints.maxWidth > 0
                ? constraints.maxWidth
                : _cardWidth;
        if (measurementWidth > 0 &&
            (_lastMeasuredFaceWidth == null ||
                (_lastMeasuredFaceWidth! - measurementWidth).abs() > 0.5)) {
          _lastMeasuredFaceWidth = measurementWidth;
          _invalidateFaceHeightMeasurement();
        }
        if (measurementWidth > 0 && widget.fixedFaceHeight == null) {
          _scheduleFaceHeightMeasurement();
        }
        final fixedH = widget.fixedFaceHeight;
        final angle = _normalizedSignedAngle(_rotationAngle);
        final normalizedAngle = _normalizedAngle(angle);
        final sideTilt = 0.01 * math.sin(angle);
        final shadowSideShift = 10.0 * math.sin(angle);
        final shadowIntensity = 0.05 + (0.07 * math.sin(angle).abs());
        final isBackVisible = normalizedAngle > (math.pi / 2) &&
            normalizedAngle < (3 * math.pi / 2);
        final faceChild = isBackVisible
            ? Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()..rotateY(math.pi),
                child: widget.back,
              )
            : widget.front;

        return Stack(
          children: [
            if (measurementWidth > 0 && fixedH == null)
              Offstage(
                child: IgnorePointer(
                  child: SizedBox(
                    width: measurementWidth,
                    child: Column(
                      children: [
                        SizedBox(
                          key: _frontFaceMeasureKey,
                          child: widget.front,
                        ),
                        SizedBox(
                          key: _backFaceMeasureKey,
                          child: widget.back,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (measurementWidth > 0 && fixedH != null && fixedH > 0)
              Offstage(
                child: IgnorePointer(
                  child: SizedBox(
                    width: measurementWidth,
                    child: Column(
                      children: [
                        SizedBox(
                          key: _frontFaceMeasureKey,
                          width: measurementWidth,
                          height: fixedH,
                          child: widget.front,
                        ),
                        SizedBox(
                          key: _backFaceMeasureKey,
                          width: measurementWidth,
                          height: fixedH,
                          child: widget.back,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0017)
                ..rotateY(angle)
                ..rotateZ(sideTilt)
                ..scale(_isDraggingHorizontally ? 0.992 : 1.0),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(r),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: shadowIntensity),
                      blurRadius: 18,
                      offset: Offset(shadowSideShift, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(r),
                  child: fixedH != null && fixedH > 0 && measurementWidth > 0
                      ? SizedBox(
                          width: measurementWidth,
                          height: fixedH,
                          child: faceChild,
                        )
                      : AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeInOutCubic,
                          alignment: Alignment.topCenter,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeInOutCubic,
                            constraints: BoxConstraints(
                              minHeight: _equalizedFaceHeight ?? 0,
                            ),
                            child: faceChild,
                          ),
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );

    final wrappedCard = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        final tapX = details.localPosition.dx;
        final isLeftHalf = tapX <= (_cardWidth / 2);
        _flipByOneFace(turnLeft: isLeftHalf);
      },
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: _onHorizontalDragCancel,
      child: cardContent,
    );

    return Padding(
      padding: widget.outerPadding,
      child: wrappedCard,
    );
  }
}
