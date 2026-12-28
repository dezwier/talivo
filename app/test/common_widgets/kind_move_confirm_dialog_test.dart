import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/kind_move_confirm_dialog.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_move_result.dart';

import '../support/pump_app.dart';

void main() {
  /// Opens the dialog for [plan] and keeps what it answered.
  Future<List<bool>> open(WidgetTester tester, KindMoveResult plan, {required bool isDeck}) async {
    final answers = <bool>[];
    await pumpLocalizedApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => answers.add(await showKindMoveConfirmDialog(context, plan, isDeck: isDeck)),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return answers;
  }

  testWidgets('a deck move says how many cards move, are dropped and leave each deck', (tester) async {
    final plan = KindMoveResult.fromJson({
      'kind': 'sentences',
      'moved_cards': 3,
      'dropped_cards': 1,
      'left_decks': [
        {'topic_id': 5, 'name': 'E', 'cards': 1},
      ],
      'hidden_left_decks': 2,
    });

    final answers = await open(tester, plan, isDeck: true);

    expect(find.text('Move this deck to Phrases?'), findsOneWidget);
    expect(find.text('3 cards move'), findsOneWidget);
    expect(find.text('1 card is not moved and leaves this deck'), findsOneWidget);
    expect(find.text('1 card leaves E'), findsOneWidget);
    expect(find.text('Removed from 2 decks you cannot see'), findsOneWidget);

    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    expect(answers, [true]);
  });

  testWidgets('a card move names the card; nothing dropped or left is not listed; Cancel says no', (tester) async {
    const plan = KindMoveResult(kind: CardKind.words, movedCards: 1);

    final answers = await open(tester, plan, isDeck: false);

    expect(find.text('Move this card to Words?'), findsOneWidget);
    expect(find.text('1 card moves'), findsOneWidget);
    expect(find.textContaining('leave'), findsNothing);
    expect(find.textContaining('Removed'), findsNothing);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answers, [false]);
  });
}
