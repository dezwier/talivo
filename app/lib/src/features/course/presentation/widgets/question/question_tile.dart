import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A raised answer tile: a darker edge under it that sinks while it is pressed, a light tap
/// haptic, an optional letter [badge] on the left and a [trailingIcon] (✓ or ✕) on the right.
/// It is always as tall, pressed or not, so the card around it keeps its size.
class QuestionTile extends StatefulWidget {
  const QuestionTile({
    super.key,
    this.tapKey,
    required this.child,
    required this.fill,
    this.onTap,
    this.badge,
    this.trailingIcon,
    this.trailingColor,
    this.border = BorderSide.none,
    this.compact = false,
  });

  /// Goes on the [InkWell], the widget a tap lands on.
  final Key? tapKey;
  final Widget child;
  final Color fill;
  final VoidCallback? onTap;
  final String? badge;
  final IconData? trailingIcon;
  final Color? trailingColor;
  final BorderSide border;

  /// A word chip (order questions): as wide as its word, smaller padding.
  final bool compact;

  @override
  State<QuestionTile> createState() => _QuestionTileState();
}

class _QuestionTileState extends State<QuestionTile> {
  bool _down = false;

  static const _slot = 28.0;

  @override
  void didUpdateWidget(covariant QuestionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onTap == null && _down) _down = false;
  }

  void _onTap() {
    HapticFeedback.selectionClick();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final depth = widget.compact ? 3.0 : 4.0;
    final sunk = _down && widget.onTap != null ? depth - 1 : 0.0;
    final radius = BorderRadius.circular(widget.compact ? 10 : 12);
    final edge = Color.lerp(widget.fill, Colors.black, 0.38)!;
    final slots = widget.badge != null || widget.trailingIcon != null;
    final padding = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 9)
        : const EdgeInsets.symmetric(horizontal: 10, vertical: 13);

    Widget? badge;
    if (widget.badge != null) {
      badge = Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: scheme.onSurfaceVariant.withValues(alpha: 0.45), width: 1.2),
        ),
        child: Text(
          widget.badge!,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
        ),
      );
    }

    final content = slots
        ? Row(
            children: [
              SizedBox(width: _slot, child: badge),
              Expanded(child: Center(child: widget.child)),
              SizedBox(
                width: _slot,
                child: widget.trailingIcon == null
                    ? null
                    : Icon(widget.trailingIcon, size: 22, color: widget.trailingColor),
              ),
            ],
          )
        : widget.compact
            ? widget.child
            : Center(child: widget.child);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 70),
      margin: EdgeInsets.only(top: sunk),
      padding: EdgeInsets.only(bottom: depth - sunk),
      decoration: BoxDecoration(color: edge, borderRadius: radius),
      child: Material(
        color: widget.fill,
        shape: RoundedRectangleBorder(borderRadius: radius, side: widget.border),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: widget.tapKey,
          onTap: widget.onTap == null ? null : _onTap,
          onHighlightChanged: (down) {
            if (widget.onTap != null && down != _down) setState(() => _down = down);
          },
          child: Padding(padding: padding, child: content),
        ),
      ),
    );
  }
}
