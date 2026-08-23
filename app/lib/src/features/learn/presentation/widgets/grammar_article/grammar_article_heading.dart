import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Title, description, and a scheduled-body notice when the article is not written yet.
class GrammarArticleHeading extends StatelessWidget {
  const GrammarArticleHeading({
    super.key,
    required this.title,
    required this.description,
    required this.hasBody,
    this.showTitle = true,
    this.largeTitle = false,
  });

  final String title;
  final String description;
  final bool hasBody;
  final bool showTitle;
  final bool largeTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final trimmedTitle = title.trim();
    final trimmedDescription = description.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle && trimmedTitle.isNotEmpty) ...[
          Text(
            trimmedTitle,
            style: (largeTitle
                    ? theme.textTheme.headlineSmall
                    : theme.textTheme.titleLarge)
                ?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
          SizedBox(
            height: trimmedDescription.isNotEmpty || !hasBody ? 10 : 4,
          ),
        ],
        if (trimmedDescription.isNotEmpty)
          Text(
            trimmedDescription,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        if (!hasBody) ...[
          const SizedBox(height: 12),
          _GrammarArticleScheduledNotice(
            message: l10n.grammarArticleScheduledNotice,
          ),
        ],
      ],
    );
  }
}

class _GrammarArticleScheduledNotice extends StatelessWidget {
  const _GrammarArticleScheduledNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.schedule_outlined,
              size: 18,
              color: colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSecondaryContainer,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
