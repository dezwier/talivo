part of 'grammar_catalog_tab.dart';

class _GrammarCatalogGroupExpansionTile extends StatefulWidget {
  const _GrammarCatalogGroupExpansionTile({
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
  State<_GrammarCatalogGroupExpansionTile> createState() =>
      _GrammarCatalogGroupExpansionTileState();
}

class _GrammarCatalogGroupExpansionTileState
    extends State<_GrammarCatalogGroupExpansionTile> {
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
  void didUpdateWidget(covariant _GrammarCatalogGroupExpansionTile oldWidget) {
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

class _FeatureGroup {
  final String key;
  final List<GrammarCatalogFeature> items;

  const _FeatureGroup({
    required this.key,
    required this.items,
  });
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.onTap,
    required this.isSelected,
    required this.categoryLabel,
    required this.cefr,
    required this.showCategoryIcon,
    required this.title,
    required this.description,
    this.isRead = false,
    this.dimWhenRead = true,
  });

  final VoidCallback onTap;
  final bool isSelected;
  final String categoryLabel;
  final String cefr;
  /// When true (CEFR grouping): show a category icon-only badge.
  /// When false (Category grouping): show the CEFR colored badge.
  final bool showCategoryIcon;
  final String title;
  final String description;
  final bool isRead;
  /// When false, read articles stay full opacity (e.g. favorites card).
  final bool dimWhenRead;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final icon = _parentCategoryIcon(context, categoryLabel);

    final cefrBg = _cefrPastelBgLocal(colorScheme, cefr);
    final cefrOnBg =
        cefrBg.computeLuminance() < 0.4 ? Colors.white : colorScheme.onSurface;

    return Material(
      color: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.14)
          : colorScheme.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Opacity(
                opacity: (dimWhenRead && isRead) ? 0.45 : 1,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (showCategoryIcon)
                      Icon(
                        icon,
                        size: 20,
                        color: _categoryPastelBgLocal(colorScheme, categoryLabel),
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cefrBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _cefrIconLocal(cefr),
                              size: 13,
                              color: cefrOnBg,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              cefr,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: cefrOnBg,
                                fontWeight: FontWeight.w900,
                                height: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (description.trim().isNotEmpty)
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Helper: deterministic icon mapping derived from YAML category prefixes.
  IconData _parentCategoryIcon(BuildContext context, String category) {
    if (category.trim().isEmpty) return Icons.book_rounded;
    final normalized = category.trim().toLowerCase().replaceAll('_', ' ');

    // Explicit overrides for the top-level grammar domains.
    switch (normalized) {
      case 'phonology':
        return Icons.hearing_rounded;
      case 'lexicon semantics':
      case 'lexonsementix':
        return Icons.library_books_rounded;
      case 'pragmatics':
        return Icons.chat_bubble_rounded;
      default:
        break;
    }

    const icons = <IconData>[
      Icons.translate_rounded,
      Icons.rule_rounded,
      Icons.format_list_bulleted_rounded,
      Icons.g_translate_rounded,
      Icons.spellcheck_rounded,
      Icons.subtitles_rounded,
      Icons.filter_alt_rounded,
      Icons.format_quote_rounded,
      Icons.auto_awesome_rounded,
      Icons.change_history_rounded,
      Icons.tonality_rounded,
      Icons.grid_view_rounded,
    ];

    var hash = 0;
    for (final codeUnit in normalized.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    final idx = hash % icons.length;
    return icons[idx];
  }

  Color _cefrPastelBgLocal(ColorScheme colorScheme, String cefr) {
    final normalized = cefr.trim().toUpperCase();
    final isDarkTheme = colorScheme.brightness == Brightness.dark;
    switch (normalized) {
      case 'A1':
        return isDarkTheme ? const Color(0xFF81C784) : const Color(0xFFC8E6C9);
      case 'A2':
        return isDarkTheme ? const Color(0xFF66BB6A) : const Color(0xFFA5D6A7);
      case 'B1':
        return isDarkTheme ? const Color(0xFF64B5F6) : const Color(0xFFBBDEFB);
      case 'B2':
        return isDarkTheme ? const Color(0xFF42A5F5) : const Color(0xFF90CAF9);
      case 'C1':
        return isDarkTheme ? const Color(0xFFFFD54F) : const Color(0xFFFFECB3);
      case 'C2':
        return isDarkTheme ? const Color(0xFFFFCA28) : const Color(0xFFFFE082);
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  Color _categoryPastelBgLocal(ColorScheme colorScheme, String categoryLabel) {
    final normalized = categoryLabel.trim().toLowerCase().replaceAll('_', ' ');
    if (normalized.isEmpty) return colorScheme.surfaceContainerHighest;
    final isDarkTheme = colorScheme.brightness == Brightness.dark;
    switch (normalized) {
      case 'phonology':
      case 'orthography':
      case 'ortography':
        return isDarkTheme ? const Color(0xFF66BB6A) : const Color(0xFFB7DCB8);
      case 'morphology':
      case 'morfology':
      case 'syntax':
      case 'lexicon semantics':
      case 'lexonsementix':
      case 'semantix':
        return isDarkTheme ? const Color(0xFF42A5F5) : const Color(0xFFA8CFF3);
      case 'pragmatics':
      case 'discourse':
      case 'discours':
        return isDarkTheme ? const Color(0xFFFFCA28) : const Color(0xFFFFE7A0);
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  IconData _cefrIconLocal(String cefr) {
    final normalized = cefr.trim().toUpperCase();
    if (normalized.startsWith('A')) return Icons.emoji_objects_rounded;
    if (normalized.startsWith('B')) return Icons.menu_book_rounded;
    if (normalized.startsWith('C')) return Icons.workspace_premium_rounded;
    return Icons.school_rounded;
  }
}

