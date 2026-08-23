import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';

class GrammarCatalogFeatureRow extends StatelessWidget {
  const GrammarCatalogFeatureRow({
    super.key,
    required this.onTap,
    required this.isSelected,
    required this.categoryLabel,
    required this.cefr,
    required this.showCategoryIcon,
    required this.title,
    required this.description,
    this.step,
    this.isRead = false,
    this.dimWhenRead = true,
    this.showReadCheck = false,
    this.isLocked = false,
    this.backgroundColor,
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
  final int? step;
  final bool isRead;
  /// When false, read articles stay full opacity (e.g. favorites card).
  final bool dimWhenRead;
  /// When true, a Talivo-green check is shown for read articles.
  final bool showReadCheck;
  /// When true, the row is greyed out and shows a lock instead of a check.
  final bool isLocked;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final icon = grammarCatalogCategoryIcon(categoryLabel);

    final cefrBg = grammarCatalogCefrPastelBg(cefr, colorScheme);
    final cefrOnBg =
        cefrBg.computeLuminance() < 0.4 ? Colors.white : colorScheme.onSurface;

    return Material(
      color: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.14)
          : (backgroundColor ?? colorScheme.surface),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Opacity(
                opacity: isLocked || (dimWhenRead && isRead) ? 0.45 : 1,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (showCategoryIcon)
                      Icon(
                        icon,
                        size: 20,
                        color: grammarCatalogCategoryPastelBg(
                          categoryLabel,
                          colorScheme,
                        ),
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
                              grammarCatalogCefrIcon(cefr),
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
                      child: Text.rich(
                        TextSpan(
                          children: [
                            if (step != null)
                              TextSpan(
                                text: '$step. ',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurface
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                            TextSpan(
                              text: title,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isLocked) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.lock_rounded,
                        key: const ValueKey<String>('grammar-catalog-feature-lock'),
                        size: 18,
                        color: colorScheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ] else if (showReadCheck && isRead) ...[
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: Color(0xFF6B8E5A),
                      ),
                    ],
                  ],
                ),
              ),
              if (description.trim().isNotEmpty)
                Opacity(
                  opacity: isLocked ? 0.45 : 1,
                  child: Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
