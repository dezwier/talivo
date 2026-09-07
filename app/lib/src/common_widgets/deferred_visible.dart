import 'package:flutter/material.dart';

/// Builds [builder] the first time this widget is in (or near) the viewport.
/// Once shown, [initiallyVisible] / [onBecameVisible] keep later remounts on
/// the real child so sliver layout does not jump from a short placeholder.
class DeferredVisible extends StatefulWidget {
  final WidgetBuilder builder;
  final Widget placeholder;
  final double prefetchMargin;
  final bool initiallyVisible;
  final VoidCallback? onBecameVisible;

  const DeferredVisible({
    super.key,
    required this.builder,
    required this.placeholder,
    this.prefetchMargin = 120,
    this.initiallyVisible = false,
    this.onBecameVisible,
  });

  @override
  State<DeferredVisible> createState() => _DeferredVisibleState();
}

class _DeferredVisibleState extends State<DeferredVisible> {
  late bool _visible = widget.initiallyVisible;
  ScrollPosition? _position;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (!identical(position, _position)) {
      _position?.removeListener(_check);
      _position = position;
      _position?.addListener(_check);
    }
    if (!_visible) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    }
  }

  @override
  void didUpdateWidget(DeferredVisible oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initiallyVisible && !_visible) {
      _visible = true;
    }
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_visible || !mounted) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.hasSize ||
        !renderObject.attached) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
      return;
    }
    if (!_isInPrefetchRange(context, widget.prefetchMargin)) return;
    setState(() => _visible = true);
    widget.onBecameVisible?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_visible) return widget.builder(context);
    return widget.placeholder;
  }
}

bool _isInPrefetchRange(BuildContext context, double prefetchMargin) {
  final renderObject = context.findRenderObject();
  if (renderObject is! RenderBox ||
      !renderObject.hasSize ||
      !renderObject.attached) {
    return false;
  }
  final screen = MediaQuery.sizeOf(context);
  final offset = renderObject.localToGlobal(Offset.zero);
  final rect = offset & renderObject.size;
  final viewRect = Rect.fromLTWH(
    0,
    -prefetchMargin,
    screen.width,
    screen.height + (2 * prefetchMargin),
  );
  return rect.overlaps(viewRect);
}
