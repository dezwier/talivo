part of 'chat_screen.dart';

class _ChatThreadScrollPhysics extends BouncingScrollPhysics {
  const _ChatThreadScrollPhysics({super.parent});

  @override
  _ChatThreadScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return _ChatThreadScrollPhysics(parent: buildParent(ancestor));
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final pin =
        position is _ChatThreadScrollPosition && position.pinToMinExtent();
    if (!pin) return super.applyBoundaryConditions(position, value);
    if (value < position.pixels &&
        position.pixels <= position.minScrollExtent) {
      return value - position.pixels;
    }
    if (value < position.minScrollExtent &&
        position.minScrollExtent < position.pixels) {
      return value - position.minScrollExtent;
    }
    return 0.0;
  }
}

class _ChatThreadScrollController extends ScrollController {
  bool pinToMinExtent = false;

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _ChatThreadScrollPosition(
      physics: physics,
      context: context,
      oldPosition: oldPosition,
      pinToMinExtent: () => pinToMinExtent,
    );
  }
}

class _ChatThreadScrollPosition extends ScrollPositionWithSingleContext {
  _ChatThreadScrollPosition({
    required super.physics,
    required super.context,
    super.oldPosition,
    required this.pinToMinExtent,
  });

  final bool Function() pinToMinExtent;

  void _pinIfNeeded() {
    if (!pinToMinExtent()) return;
    final target = minScrollExtent;
    if (pixels != target) correctPixels(target);
  }

  @override
  bool applyViewportDimension(double viewportDimension) {
    final changed = super.applyViewportDimension(viewportDimension);
    _pinIfNeeded();
    return changed;
  }

  @override
  bool applyContentDimensions(double min, double max) {
    final changed = super.applyContentDimensions(min, max);
    _pinIfNeeded();
    return changed;
  }

  @override
  void goBallistic(double velocity) {
    if (pinToMinExtent()) {
      _pinIfNeeded();
      goIdle();
      return;
    }
    super.goBallistic(velocity);
  }
}
