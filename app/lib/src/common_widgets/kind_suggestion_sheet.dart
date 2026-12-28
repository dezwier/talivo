import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/kind_move_confirm_dialog.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_suggestion.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Asks whether to move [suggestions] (all toward one kind) to that subject. True to move them,
/// false to keep them; null when the sheet was closed without an answer. [onRoute] gets the
/// sheet's route, to remove it before the user does.
Future<bool?> showKindSuggestionSheet(
  BuildContext context,
  List<KindSuggestion> suggestions, {
  ValueChanged<Route<dynamic>>? onRoute,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheet) {
      onRoute?.call(ModalRoute.of(sheet)!);
      return KindSuggestionSheet(suggestions: suggestions);
    },
  );
}

class KindSuggestionSheet extends StatelessWidget {
  const KindSuggestionSheet({super.key, required this.suggestions});

  final List<KindSuggestion> suggestions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final toPhrases = suggestions.first.suggestedKind == CardKind.sentences;
    final count = suggestions.length;
    final left = decksLeftBy(suggestions);
    final deckLines = leftDeckLines(l10n, left.decks, left.hidden);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? AppColors.darkBackground : AppColors.lightBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              const SizedBox(height: 20),
              Text(
                toPhrases ? l10n.kindSuggestionToPhrasesTitle(count) : l10n.kindSuggestionToWordsTitle(count),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              // The terms scroll, and a long list of decks: the buttons stay on screen.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final suggestion in suggestions)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(suggestion.term, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                        ),
                    ],
                  ),
                ),
              ),
              if (deckLines.isNotEmpty) ...[
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.25),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final line in [l10n.kindSuggestionWhenMoved, ...deckLines])
                          Text(
                            line,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(toPhrases ? l10n.kindSuggestionMoveToPhrases : l10n.kindSuggestionMoveToWords),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.kindSuggestionKeep),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
