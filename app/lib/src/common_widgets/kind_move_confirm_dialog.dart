import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/kind_picker_row.dart';
import 'package:archipelago/src/features/shared/domain/kind_move_result.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// What a move says of the decks it takes cards out of: each by name, the [hidden] ones counted.
List<String> leftDeckLines(AppLocalizations l10n, List<LeftDeck> decks, int hidden) => [
      for (final deck in decks) l10n.kindMoveLeavesDeck(deck.cards, deck.name),
      if (hidden > 0) l10n.kindMoveLeavesHiddenDecks(hidden),
    ];

/// Says what [plan] does and asks whether to go on. False when closed without an answer.
Future<bool> showKindMoveConfirmDialog(BuildContext context, KindMoveResult plan, {required bool isDeck}) async {
  final move = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      final subject = kindSubjectName(l10n, plan.kind);
      final lines = [
        l10n.kindMoveCardsMoved(plan.movedCards),
        if (plan.droppedCards > 0) l10n.kindMoveCardsDropped(plan.droppedCards),
        ...leftDeckLines(l10n, plan.leftDecks, plan.hiddenLeftDecks),
      ];
      return AlertDialog(
        title: Text(isDeck ? l10n.kindMoveDeckTitle(subject) : l10n.kindMoveCardTitle(subject)),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final line in lines) Text(line)],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.kindMoveConfirm),
          ),
        ],
      );
    },
  );
  return move ?? false;
}
