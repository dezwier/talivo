import 'package:flutter/material.dart';

class GrammarCatalogGroupExpansionTile extends StatefulWidget {
  const GrammarCatalogGroupExpansionTile({
    super.key,
    required this.theme,
    required this.groupKey,
    required this.isExpanded,
    required this.onExpandedChanged,
    required this.title,
    required this.children,
  });

  final ThemeData theme;
  final String groupKey;
  final bool isExpanded;
  final ValueChanged<bool> onExpandedChanged;
  final Widget title;
  final List<Widget> children;

  @override
  State<GrammarCatalogGroupExpansionTile> createState() =>
      _GrammarCatalogGroupExpansionTileState();
}

class _GrammarCatalogGroupExpansionTileState
    extends State<GrammarCatalogGroupExpansionTile> {
  final ExpansionTileController _controller = ExpansionTileController();

  /// After the drawer is torn down and rebuilt, expanded groups match persisted
  /// keys immediately; animating size/opacity on that first frame makes the list
  /// report the wrong max scroll extent while the shell restores scroll offset.
  bool _firstLayoutPassDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _firstLayoutPassDone = true);
    });
  }

  bool get _instantExpandedLayout =>
      !_firstLayoutPassDone && widget.isExpanded;

  @override
  void didUpdateWidget(covariant GrammarCatalogGroupExpansionTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isExpanded != oldWidget.isExpanded) {
      if (widget.isExpanded) {
        _controller.expand();
      } else {
        _controller.collapse();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = widget.theme.colorScheme.onSurface;
    return Theme(
      data: widget.theme.copyWith(
        dividerColor: Colors.transparent,
        unselectedWidgetColor: onSurface.withValues(alpha: 0.6),
      ),
      child: ExpansionTile(
        key: ValueKey<String>('ggc_${widget.groupKey}'),
        controller: _controller,
        initiallyExpanded: widget.isExpanded,
        dense: true,
        minTileHeight: 0,
        tilePadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 5,
        ),
        childrenPadding: EdgeInsets.zero,
        expansionAnimationStyle: _instantExpandedLayout
            ? AnimationStyle.noAnimation
            : const AnimationStyle(
                duration: Duration(milliseconds: 280),
                curve: Curves.easeInOutCubic,
              ),
        onExpansionChanged: widget.onExpandedChanged,
        title: widget.title,
        trailing: AnimatedRotation(
          duration: _instantExpandedLayout
              ? Duration.zero
              : const Duration(milliseconds: 200),
          turns: widget.isExpanded ? 0.25 : 0,
          child: Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: onSurface.withValues(alpha: 0.6),
          ),
        ),
        children: [
          AnimatedOpacity(
            opacity: widget.isExpanded ? 1.0 : 0.0,
            duration: _instantExpandedLayout
                ? Duration.zero
                : const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: widget.children,
            ),
          ),
        ],
      ),
    );
  }
}
