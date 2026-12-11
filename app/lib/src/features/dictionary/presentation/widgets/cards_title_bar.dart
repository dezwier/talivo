import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Title row at the top of the Cards tab: "My cards" and how many match the filters.
class CardsTitleBar extends StatelessWidget {
  const CardsTitleBar({super.key, this.cardCountListenable});

  /// Cards matching the current filters; nothing shows until it is known.
  final ValueListenable<int?>? cardCountListenable;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final countStyle = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final listenable = cardCountListenable;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SizedBox(
        height: CircularHeaderActionButton.size,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              Icons.style_outlined,
              size: 20,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(child: ScreenTitleText(title: l10n.cardsMyCards)),
            if (listenable != null)
              ValueListenableBuilder<int?>(
                valueListenable: listenable,
                builder: (context, count, _) => count == null
                    ? const SizedBox.shrink()
                    : Text(
                        l10n.cardsMyCardsCount(count),
                        key: const ValueKey<String>('cards-title-count'),
                        style: countStyle,
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
