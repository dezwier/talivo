import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_colors.dart';

/// Tappable [child] that shows a viewport-clamped popover below it.
class CefrInPlacePopover extends StatefulWidget {
  const CefrInPlacePopover({
    super.key,
    required this.semanticLabel,
    required this.builder,
    required this.child,
    this.enabled = true,
  });

  final String semanticLabel;
  final WidgetBuilder builder;
  final Widget child;
  final bool enabled;

  @override
  State<CefrInPlacePopover> createState() => _CefrInPlacePopoverState();
}

class _CefrInPlacePopoverState extends State<CefrInPlacePopover> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

  @override
  void didUpdateWidget(covariant CefrInPlacePopover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_entry != null) {
      _entry!.markNeedsBuild();
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
  }

  void _toggle() {
    if (!widget.enabled) return;
    if (_entry != null) {
      _removeOverlay();
      return;
    }
    final overlay = Overlay.of(context);
    final captured = InheritedTheme.capture(from: context, to: overlay.context);
    _entry = OverlayEntry(
      builder: (ctx) => captured.wrap(
        _CefrPopoverOverlay(
          link: _link,
          onDismiss: _removeOverlay,
          child: widget.builder(ctx),
        ),
      ),
    );
    overlay.insert(_entry!);
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: Semantics(
        button: true,
        enabled: widget.enabled,
        excludeSemantics: true,
        label: widget.semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? _toggle : null,
          child: widget.child,
        ),
      ),
    );
  }
}

class CefrPopoverLine {
  const CefrPopoverLine({required this.label, this.done = false});

  final String label;
  final bool done;
}

/// Heading plus checklist rows for CEFR and XP popovers.
class CefrPopoverList extends StatelessWidget {
  const CefrPopoverList({
    super.key,
    required this.heading,
    required this.lines,
  });

  final String heading;
  final List<CefrPopoverLine> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          heading,
          style: theme.textTheme.labelLarge?.copyWith(
            color: colorScheme.onInverseSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (lines.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    line.done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked,
                    size: 16,
                    color: line.done
                        ? colorScheme.tertiary
                        : colorScheme.onInverseSurface.withValues(alpha: 0.7),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      line.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onInverseSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _CefrPopoverOverlay extends StatelessWidget {
  const _CefrPopoverOverlay({
    required this.link,
    required this.onDismiss,
    required this.child,
  });

  final LayerLink link;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final theme = Theme.of(context);
    // Same dark panel in both themes (light inverseSurface), so dark mode
    // does not flip this tooltip to a light sheet.
    final panelColor = AppColors.lightInverseSurface;
    final onPanel = AppColors.lightOnInverseSurface;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
          ),
        ),
        CompositedTransformFollower(
          link: link,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.topRight,
          offset: const Offset(0, 6),
          child: _ViewportClamped(
            margin: 12,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (size.width - padding.left - padding.right - 24)
                    .clamp(200, 320),
                maxHeight: (size.height * 0.45).clamp(120, 360),
              ),
              child: Theme(
                data: theme.copyWith(
                  colorScheme: theme.colorScheme.copyWith(
                    inverseSurface: panelColor,
                    onInverseSurface: onPanel,
                  ),
                ),
                child: Material(
                  elevation: 8,
                  color: panelColor,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: SingleChildScrollView(child: child),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ViewportClamped extends StatefulWidget {
  const _ViewportClamped({
    required this.child,
    required this.margin,
  });

  final Widget child;
  final double margin;

  @override
  State<_ViewportClamped> createState() => _ViewportClampedState();
}

class _ViewportClampedState extends State<_ViewportClamped> {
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
