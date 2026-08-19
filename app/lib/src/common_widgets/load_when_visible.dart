import 'package:flutter/material.dart';

/// Invokes [onVisible] the first time [child] intersects the viewport
/// (plus [prefetchMargin]). Used to defer dictionary fetches until the
/// card list is about to appear.
class LoadWhenVisible extends StatefulWidget {
  final VoidCallback onVisible;
  final double prefetchMargin;
  final Widget child;

  const LoadWhenVisible({
    super.key,
    required this.onVisible,
    this.prefetchMargin = 400,
    required this.child,
  });

  @override
  State<LoadWhenVisible> createState() => _LoadWhenVisibleState();
}

class _LoadWhenVisibleState extends State<LoadWhenVisible> {
  bool _notified = false;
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_notified || !mounted) return;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.hasSize ||
        !renderObject.attached) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _check());
      return;
    }
    if (!_isInPrefetchRange(context, widget.prefetchMargin)) return;
    _notified = true;
    widget.onVisible();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Builds [builder] the first time this widget is in (or near) the viewport.
/// Keeps the built child afterwards so scrolling back is cheap.
class DeferredVisible extends StatefulWidget {
  final WidgetBuilder builder;
  final Widget placeholder;
  final double prefetchMargin;

  const DeferredVisible({
    super.key,
    required this.builder,
    required this.placeholder,
    this.prefetchMargin = 120,
  });

  @override
  State<DeferredVisible> createState() => _DeferredVisibleState();
}

class _DeferredVisibleState extends State<DeferredVisible> {
  bool _visible = false;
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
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
