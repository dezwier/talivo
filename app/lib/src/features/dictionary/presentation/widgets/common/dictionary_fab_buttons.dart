import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';

/// The Words Cards screen's floating buttons, round ([FloatingRoundButton]): the filter, the
/// view ([CardsViewButton]) and, in the primary colour, the main action (create).
class DictionaryFabButtons extends StatelessWidget {
  /// Null hides the filter button (logged out).
  final VoidCallback? onFilteringPressed;

  /// A search or a filter (the topic decks aside) narrows the cards: the filter button shows a dot.
  final bool filterActive;
  final bool showViewButton;
  final Key? filterButtonKey;
  final Key? createButtonKey;
  final VoidCallback? onCreatePressed;
  final String createFabTooltip;

  const DictionaryFabButtons({
    super.key,
    this.onFilteringPressed,
    this.filterActive = false,
    this.showViewButton = false,
    this.filterButtonKey,
    this.createButtonKey,
    this.onCreatePressed,
    this.createFabTooltip = '',
  });

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      if (onFilteringPressed != null)
        FloatingRoundButton(
          key: filterButtonKey,
          symbol: 'line.3.horizontal.decrease',
          icon: Icons.filter_list,
          tooltip: 'Filter',
          badge: filterActive,
          onPressed: onFilteringPressed,
        ),
      if (showViewButton) const CardsViewButton(),
      if (onCreatePressed != null)
        FloatingRoundButton(
          key: createButtonKey,
          symbol: 'plus',
          icon: Icons.add,
          tooltip: createFabTooltip.isNotEmpty ? createFabTooltip : 'Create',
          prominent: true,
          onPressed: onCreatePressed,
        ),
    ];
    // Round buttons in a column, as on iOS: room between them, not touching.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (index, button) in buttons.indexed) ...[
          if (index > 0) const SizedBox(height: 10),
          button,
        ],
      ],
    );
  }
}
