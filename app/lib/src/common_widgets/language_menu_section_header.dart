import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Small tertiary section label for language dropdowns.
class LanguageMenuSectionHeaderTile extends StatelessWidget {
  const LanguageMenuSectionHeaderTile({
    super.key,
    required this.header,
    required this.label,
  });

  final LearningLanguageSectionHeader header;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header.showDividerAbove)
          Container(
            height: 1,
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: scheme.outline.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        Text(label, style: style),
      ],
    );
  }
}

String languageMenuSectionLabel(
  AppLocalizations l10n,
  LearningLanguageSectionHeader header,
) {
  switch (header.section) {
    case LanguageMenuSection.learning:
      return header.itemCount == 1
          ? l10n.langSectionLearning
          : l10n.langSectionLearningPlural;
    case LanguageMenuSection.living:
      return l10n.langSectionLiving;
    case LanguageMenuSection.ancient:
      return l10n.langSectionAncient;
    case LanguageMenuSection.fictional:
      return l10n.langSectionFictional;
  }
}
