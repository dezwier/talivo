import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Info control that lists CEFR milestones in a viewport-clamped popover.
class CefrMilestoneInfoButton extends StatefulWidget {
  const CefrMilestoneInfoButton({
    super.key,
    required this.cefr,
  });

  final OverallCefrProgress cefr;

  @override
  State<CefrMilestoneInfoButton> createState() => _CefrMilestoneInfoButtonState();
}

class _CefrMilestoneInfoButtonState extends State<CefrMilestoneInfoButton> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _entry;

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
    if (_entry != null) {
      _removeOverlay();
      return;
    }
    final overlay = Overlay.of(context);
    final captured = InheritedTheme.capture(from: context, to: overlay.context);
    _entry = OverlayEntry(
      builder: (ctx) => captured.wrap(
        _CefrMilestoneOverlay(
          link: _link,
          cefr: widget.cefr,
          onDismiss: _removeOverlay,
        ),
      ),
    );
    overlay.insert(_entry!);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return CompositedTransformTarget(
      link: _link,
      child: IconButton(
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
        tooltip: l10n.cefrMilestoneInfoLabel,
        onPressed: _toggle,
        icon: Icon(
          Icons.info_outline_rounded,
          size: 20,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

class _CefrMilestoneOverlay extends StatelessWidget {
  const _CefrMilestoneOverlay({
    required this.link,
    required this.cefr,
    required this.onDismiss,
  });

  final LayerLink link;
  final OverallCefrProgress cefr;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);

    final next = cefr.nextLevel;
    final heading = cefr.level == null
        ? l10n.cefrReachA1Hint
        : next == null
            ? l10n.cefrMilestoneC2Heading
            : l10n.cefrMilestoneNextHeading(next);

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
              child: Material(
                elevation: 8,
                color: colorScheme.inverseSurface,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: SingleChildScrollView(
                    child: Column(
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
                        if (cefr.milestones.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          for (final milestone in cefr.milestones)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    milestone.complete
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked,
                                    size: 16,
                                    color: milestone.complete
                                        ? colorScheme.tertiary
                                        : colorScheme.onInverseSurface
                                            .withValues(alpha: 0.7),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      cefrMilestoneLabel(l10n, milestone),
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onInverseSurface,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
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

/// Shifts [child] so it stays inside the overlay after the first layout.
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
