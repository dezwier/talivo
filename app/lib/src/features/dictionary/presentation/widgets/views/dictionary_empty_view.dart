import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class DictionaryEmptyView extends StatelessWidget {
  /// The subject of the Cards screen: the community decks offered are of this kind.
  final CardKind kind;

  /// Extra space below the public topic islands (e.g. Cards hub) for longer scroll.
  final double extraBottomSpacing;

  /// No connection to add cards with: only says there are none.
  final bool readOnly;

  const DictionaryEmptyView({
    super.key,
    required this.kind,
    this.extraBottomSpacing = 0,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 94, 16, 16),
      child: Column(
        children: [
          Icon(
            Icons.view_carousel_outlined,
            size: 64,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 16),
          Text(
            'No cards yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (!readOnly) ...[
            const SizedBox(height: 8),
            Text(
              'Create new cards or remove your filters',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 40),
            Text(
              AppLocalizations.of(context)!.cardsOrAddFromCommunityDecks,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            CommunityDecksCardSection(kind: kind),
          ],
          if (extraBottomSpacing > 0) SizedBox(height: extraBottomSpacing),
        ],
      ),
    );
  }
}
