import 'package:flutter/material.dart';

const double kHeaderListOverlayMargin = 12;
const double kHeaderListOverlayGap = 6;
const double kHeaderListOverlayMaxHeight = 320;
const double kHeaderListOverlayRadius = 14;
const Duration kHeaderListOverlayFadeDuration = Duration(milliseconds: 180);

/// Top edge of a header dropdown, just below [buttonKey] in [overlay].
double? headerListOverlayTop({
  required GlobalKey buttonKey,
  required OverlayState overlay,
}) {
  final buttonBox = buttonKey.currentContext?.findRenderObject() as RenderBox?;
  if (buttonBox == null || !buttonBox.hasSize) return null;
  final overlayBox = overlay.context.findRenderObject() as RenderBox?;
  if (overlayBox == null) return null;
  final origin = buttonBox.localToGlobal(Offset.zero, ancestor: overlayBox);
  return origin.dy + buttonBox.size.height + kHeaderListOverlayGap;
}

/// Full-width header dropdown: elevation, rounded corners, and a thin border.
OverlayEntry insertHeaderListOverlay({
  required BuildContext context,
  required double top,
  required Widget child,
  required VoidCallback onDismiss,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final panelKey = GlobalKey<_HeaderListOverlayPanelState>();
  final entry = OverlayEntry(
    builder: (context) {
      return _HeaderListOverlayPanel(
        key: panelKey,
        top: top,
        maxWidth: width - 2 * kHeaderListOverlayMargin,
        onDismiss: onDismiss,
        child: child,
      );
    },
  );
  Overlay.of(context).insert(entry);
  return entry;
}

class _HeaderListOverlayPanel extends StatefulWidget {
  const _HeaderListOverlayPanel({
    super.key,
    required this.top,
    required this.maxWidth,
    required this.onDismiss,
    required this.child,
  });

  final double top;
  final double maxWidth;
  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<_HeaderListOverlayPanel> createState() => _HeaderListOverlayPanelState();
}

class _HeaderListOverlayPanelState extends State<_HeaderListOverlayPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: kHeaderListOverlayFadeDuration,
    );
    _opacity = CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic);
    _fade.forward();
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: widget.onDismiss,
          ),
        ),
        Positioned(
          left: kHeaderListOverlayMargin,
          right: kHeaderListOverlayMargin,
          top: widget.top,
          child: FadeTransition(
            key: const ValueKey<String>('header-list-overlay-fade'),
            opacity: _opacity,
            child: Material(
              key: const ValueKey<String>('header-list-overlay'),
              elevation: 10,
              color: theme.colorScheme.surface,
              shadowColor: Colors.black.withValues(alpha: 0.18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(kHeaderListOverlayRadius),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: kHeaderListOverlayMaxHeight,
                  maxWidth: widget.maxWidth,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Subtle inset line between rows in header dropdowns.
class HeaderListOverlaySeparator extends StatelessWidget {
  const HeaderListOverlaySeparator({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Divider(
      height: 1,
      thickness: 1,
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
      indent: 16,
      endIndent: 16,
    );
  }
}
