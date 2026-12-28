import 'package:flutter/material.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The subject's name, as the tabs and study modes show it.
String kindSubjectName(AppLocalizations l10n, CardKind kind) => switch (kind) {
      CardKind.words => l10n.studyModeVocabulary,
      CardKind.sentences => l10n.studyModePhrases,
    };

/// "Lives in": Words or Phrases, for a deck or a card.
class KindPickerRow extends StatelessWidget {
  const KindPickerRow({super.key, required this.value, required this.onChanged, required this.enabled});

  final CardKind value;
  final ValueChanged<CardKind> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Text(l10n.kindPickerLabel, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(width: 12),
        Expanded(
          child: SegmentedButton<CardKind>(
            segments: [
              for (final kind in CardKind.values)
                ButtonSegment(value: kind, label: Text(kindSubjectName(l10n, kind))),
            ],
            selected: {value},
            showSelectedIcon: false,
            onSelectionChanged: enabled ? (selection) => onChanged(selection.first) : null,
          ),
        ),
      ],
    );
  }
}
