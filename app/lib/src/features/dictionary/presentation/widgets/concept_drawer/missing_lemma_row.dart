import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Placeholder row shown when a card has no translation in a language yet: a
/// muted pending hint. The nightly jobs make it (api `crons.yaml`).
class MissingLemmaRow extends StatelessWidget {
  final String languageCode;
  final bool centeredLayout;

  const MissingLemmaRow({
    super.key,
    required this.languageCode,
    this.centeredLayout = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        LanguageFlagWidget(
          languageCode: languageCode,
          size: 18,
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              AppLocalizations.of(context)!.dictionaryCardContentPending,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w400,
                fontStyle: FontStyle.italic,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
              textAlign: centeredLayout ? TextAlign.center : TextAlign.start,
            ),
          ),
        ),
      ],
    );
    if (centeredLayout) {
      return Align(
        alignment: Alignment.center,
        child: row,
      );
    }
    return row;
  }
}
