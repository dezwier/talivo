import 'package:flutter/material.dart';

/// Shifts [child] so its painted bounds stay inside the nearest overlay.
class ViewportClamped extends StatefulWidget {
  const ViewportClamped({
    super.key,
    required this.child,
    required this.margin,
  });

  final Widget child;
  final double margin;

  @override
  State<ViewportClamped> createState() => ViewportClampedState();
}

class ViewportClampedState extends State<ViewportClamped> {
  Offset _shift = Offset.zero;
  bool _didClamp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _clampToOverlay());
  }

  void _clampToOverlay() {
    if (!mounted || _didClamp) return;
    _didClamp = true;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final overlay = Overlay.maybeOf(context);
    final overlayBox = overlay?.context.findRenderObject() as RenderBox?;
    final origin = overlayBox?.localToGlobal(Offset.zero) ?? Offset.zero;
    final viewSize = overlayBox?.size ?? MediaQuery.sizeOf(context);
    final local = box.localToGlobal(Offset.zero) - origin;
    final size = box.size;
    final margin = widget.margin;
    var dx = 0.0;
    var dy = 0.0;
    if (size.width >= viewSize.width - margin * 2) {
      dx = margin - local.dx;
    } else if (local.dx < margin) {
      dx = margin - local.dx;
    } else if (local.dx + size.width > viewSize.width - margin) {
      dx = viewSize.width - margin - (local.dx + size.width);
    }
    if (size.height >= viewSize.height - margin * 2) {
      dy = margin - local.dy;
    } else if (local.dy < margin) {
      dy = margin - local.dy;
    } else if (local.dy + size.height > viewSize.height - margin) {
      dy = viewSize.height - margin - (local.dy + size.height);
    }
    if (dx != 0 || dy != 0) {
      setState(() => _shift = Offset(dx, dy));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: _shift,
      child: widget.child,
    );
  }
}
