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

  @override
  void initState() {
    super.initState();
    if (widget.isExpanded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.expand();
      });
    }
  }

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
        dense: true,
        minTileHeight: 0,
        tilePadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 5,
        ),
        childrenPadding: EdgeInsets.zero,
        expansionAnimationStyle: AnimationStyle(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOutCubic,
        ),
        onExpansionChanged: widget.onExpandedChanged,
        title: widget.title,
        trailing: AnimatedRotation(
          duration: const Duration(milliseconds: 200),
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
            duration: const Duration(milliseconds: 260),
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
