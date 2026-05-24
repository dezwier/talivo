import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// Horizontal offset + tilt applied while dragging or animating dismiss / snap-back.
typedef _SwipePose = ({Offset offset, double rotation});

class DictionaryCardSwipeShellController {
  Future<void> Function()? _swipeLeft;
  Future<void> Function()? _swipeRight;

  Future<void> swipeLeft() async {
    await _swipeLeft?.call();
  }

  Future<void> swipeRight() async {
    await _swipeRight?.call();
  }
}

/// Practice-style horizontal drag shell: tilt, green-right / red-left fades, fly-off dismiss.
class DictionaryCardSwipeShell extends StatefulWidget {
  final Widget child;
  final void Function(bool swipedRight) onDismissed;
  final VoidCallback? onDismissWillStart;
  final EdgeInsets contentPadding;
  final bool enabled;
  final DictionaryCardSwipeShellController? controller;
  final Object? resetTrigger;

  const DictionaryCardSwipeShell({
    super.key,
    required this.child,
    required this.onDismissed,
    this.onDismissWillStart,
    this.contentPadding = EdgeInsets.zero,
    this.enabled = true,
    this.controller,
    this.resetTrigger,
  });

  @override
  State<DictionaryCardSwipeShell> createState() =>
      _DictionaryCardSwipeShellState();
}

class _DictionaryCardSwipeShellState extends State<DictionaryCardSwipeShell>
    with SingleTickerProviderStateMixin {
  static const double dismissThreshold = 110;
  static const double maxTilt = 0.22;
  static const _SwipePose _centerPose = (offset: Offset.zero, rotation: 0);

  late final AnimationController _controller;
  late final ValueNotifier<_SwipePose> _pose;
  Animation<Offset>? _offsetAnimation;
  Animation<double>? _rotationAnimation;
  bool _locked = false;
  double _cardWidth = 0;

  Offset get _dragOffset => _pose.value.offset;

  double get _rotation => _pose.value.rotation;

  @override
  void initState() {
    super.initState();
    _pose = ValueNotifier(_centerPose);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(_onControllerTick);
    widget.controller?._swipeLeft = _swipeLeft;
    widget.controller?._swipeRight = _swipeRight;
  }

  @override
  void didUpdateWidget(covariant DictionaryCardSwipeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.resetTrigger != widget.resetTrigger) {
      _resetSwipeState();
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._swipeLeft = null;
      oldWidget.controller?._swipeRight = null;
      widget.controller?._swipeLeft = _swipeLeft;
      widget.controller?._swipeRight = _swipeRight;
    }
  }

  @override
  void dispose() {
    widget.controller?._swipeLeft = null;
    widget.controller?._swipeRight = null;
    _controller.dispose();
    _pose.dispose();
    super.dispose();
  }

  void _onControllerTick() {
    if (!mounted) return;
    if (_offsetAnimation == null || _rotationAnimation == null) return;
    _pose.value = (
      offset: _offsetAnimation!.value,
      rotation: _rotationAnimation!.value,
    );
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_locked || !widget.enabled) return;
    final nextOffset = _dragOffset + Offset(details.delta.dx, 0);
    final tilt = (nextOffset.dx / 380).clamp(-1.0, 1.0) * maxTilt;
    _pose.value = (offset: nextOffset, rotation: tilt);
  }

  Future<void> _animateBackToCenter() async {
    final beginOffset = _dragOffset;
    final beginRotation = _rotation;
    _offsetAnimation =
        Tween<Offset>(begin: beginOffset, end: Offset.zero).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _rotationAnimation = Tween<double>(begin: beginRotation, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    await _controller.forward(from: 0);
    if (!mounted) return;
    // reset() notifies the listener at t=0, which would re-apply the tween's
    // begin (release position). Clear tweens and zero state first.
    _offsetAnimation = null;
    _rotationAnimation = null;
    _controller.reset();
    _pose.value = _centerPose;
  }

  Future<void> _dismiss({
    required bool swipedRight,
    required double cardWidth,
  }) async {
    widget.onDismissWillStart?.call();
    _locked = true;
    final targetDx = swipedRight ? cardWidth * 1.4 : -cardWidth * 1.4;
    _offsetAnimation = Tween<Offset>(
      begin: _dragOffset,
      end: Offset(targetDx, 0),
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInCubic));
    _rotationAnimation = Tween<double>(
      begin: _rotation,
      end: swipedRight ? maxTilt : -maxTilt,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInCubic));
    await _controller.forward(from: 0);
    if (!mounted) return;
    widget.onDismissed(swipedRight);
    // Parent hides this shell; offset/rotation stay at fly-off values.
  }

  void _onPanEnd(DragEndDetails details, double cardWidth) {
    if (_locked || !widget.enabled) return;
    final velocityX = details.velocity.pixelsPerSecond.dx;
    final shouldSwipeRight =
        _dragOffset.dx > dismissThreshold || velocityX > 700;
    final shouldSwipeLeft =
        _dragOffset.dx < -dismissThreshold || velocityX < -700;
    if (shouldSwipeRight) {
      _dismiss(swipedRight: true, cardWidth: cardWidth);
      return;
    }
    if (shouldSwipeLeft) {
      _dismiss(swipedRight: false, cardWidth: cardWidth);
      return;
    }
    _animateBackToCenter();
  }

  Future<void> _swipeLeft() async {
    if (_locked || !widget.enabled || _cardWidth <= 0) return;
    _triggerSwipeEndLikeGesture(swipedRight: false);
  }

  Future<void> _swipeRight() async {
    if (_locked || !widget.enabled || _cardWidth <= 0) return;
    _triggerSwipeEndLikeGesture(swipedRight: true);
  }

  void _triggerSwipeEndLikeGesture({required bool swipedRight}) {
    final direction = swipedRight ? 1.0 : -1.0;
    final seededDx = direction * (dismissThreshold + 1);
    final seededTilt = (seededDx / 380).clamp(-1.0, 1.0) * maxTilt;
    _pose.value = (offset: Offset(seededDx, 0), rotation: seededTilt);
    final details = DragEndDetails(
      velocity: Velocity(pixelsPerSecond: Offset(direction * 800, 0)),
    );
    _onPanEnd(details, _cardWidth);
  }

  void _resetSwipeState() {
    _locked = false;
    _offsetAnimation = null;
    _rotationAnimation = null;
    _controller.stop();
    _controller.reset();
    _pose.value = _centerPose;
  }

  Widget _swipeDirectionTint({
    required BuildContext context,
    required bool showRight,
    required bool showLeft,
  }) {
    if (!showRight && !showLeft) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    final horizontalGradient = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: showRight
          ? [
              Colors.transparent,
              Colors.green.shade400.withValues(alpha: 0.22),
              Colors.green.shade500.withValues(alpha: 0.48),
            ]
          : [
              colorScheme.error.withValues(alpha: 0.48),
              colorScheme.error.withValues(alpha: 0.22),
              Colors.transparent,
            ],
      stops: showRight ? const [0.0, 0.52, 1.0] : const [0.0, 0.48, 1.0],
    );

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.transparent,
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
        stops: [0.0, 0.1, 0.9, 1.0],
      ).createShader(bounds),
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: horizontalGradient),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // When disabled mid-dismiss, still apply the fly-off transform (_locked) so the
    // card does not snap back to center for a frame.
    if (!widget.enabled && !_locked) return widget.child;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        _cardWidth = width;
        return ValueListenableBuilder<_SwipePose>(
          valueListenable: _pose,
          builder: (context, pose, cardChild) {
            final confidence =
                (pose.offset.dx.abs() / dismissThreshold).clamp(0.0, 1.0);
            final horizontalDragExtent = confidence;
            final showRight = pose.offset.dx > 8;
            final showLeft = pose.offset.dx < -8;

            return DictionaryCardInteractionScope(
              horizontalDragExtent: horizontalDragExtent,
              child: Stack(
                alignment: Alignment.topCenter,
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: -24,
                    bottom: -24,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 90),
                        opacity: confidence > 0.02 ? confidence : 0,
                        child: _swipeDirectionTint(
                          context: context,
                          showRight: showRight,
                          showLeft: showLeft,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: widget.contentPadding,
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragUpdate: _onPanUpdate,
                      onHorizontalDragEnd: (details) =>
                          _onPanEnd(details, width),
                      child: Transform.translate(
                        offset: pose.offset,
                        child: Transform.rotate(
                          angle: pose.rotation,
                          child: cardChild,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
          child: widget.child,
        );
      },
    );
  }
}
