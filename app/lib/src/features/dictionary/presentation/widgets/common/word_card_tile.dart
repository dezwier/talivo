import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';

/// A word as a small card of the Cards grid ([CardTile]): its picture and, under it, the word,
/// nothing else. The front is in the learning language and the back in the native one; in the
/// [test] view the native one is the front, to recall the word from. A tap opens the word's
/// full card ([onTap]).
class WordCardTile extends StatelessWidget {
  const WordCardTile({
    super.key,
    required this.item,
    required this.nativeLanguage,
    required this.learningLanguage,
    required this.onTap,
    this.test = false,
  });

  final PairedDictionaryItem item;
  final String? nativeLanguage;
  final String? learningLanguage;
  final VoidCallback? onTap;
  final bool test;

  /// Under the square picture: two lines of the word.
  static const _wordHeight = 44.0;

  /// A tile's height in a cell [cellWidth] wide.
  static double heightFor(double cellWidth) => cellWidth + _wordHeight;

  static String tileKey(int conceptId) => 'word-card-tile-$conceptId';
  static ValueKey<String> faceKey(String languageCode) => ValueKey<String>('word-card-face-${languageCode.toLowerCase()}');

  DictionaryCard? _card(String? language, {required int fallback}) {
    final code = language?.trim().toLowerCase() ?? '';
    final card = code.isEmpty ? null : item.getCardByLanguage(code);
    return card ?? (item.cards.length > fallback ? item.cards[fallback] : null);
  }

  @override
  Widget build(BuildContext context) {
    final learning = _card(learningLanguage, fallback: 0);
    final native = _card(nativeLanguage, fallback: 1);
    return CardTile(
      key: ValueKey<String>(tileKey(item.conceptId)),
      identity: (item.conceptId, test),
      front: _face(context, test ? native : learning),
      back: _face(context, test ? learning : native),
      onTap: onTap,
    );
  }

  Widget _face(BuildContext context, DictionaryCard? card) {
    final theme = Theme.of(context);
    final word = card?.translation.trim() ?? '';
    return Column(
      key: card == null ? null : faceKey(card.languageCode),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: LayoutBuilder(
            builder: (context, constraints) => IgnorePointer(
              child: ConceptImageWidget(item: item, edgeToEdge: true, size: constraints.maxWidth),
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: Text(
                word.isEmpty ? '—' : word,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: AppTypography.wordFontFamily,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The Words grid as a sliver: [itemCount] small cards in rows ([CardTileRow]), each built by
/// [tileBuilder] as its row comes into view.
class WordCardGridSliver extends StatelessWidget {
  const WordCardGridSliver({super.key, required this.itemCount, required this.tileBuilder});

  final int itemCount;
  final IndexedWidgetBuilder tileBuilder;

  static const padding = EdgeInsets.fromLTRB(16, 16, 16, 0);

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: padding,
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = CardTileRow.columnsFor(constraints.crossAxisExtent);
          final height = WordCardTile.heightFor(CardTileRow.cellWidth(constraints.crossAxisExtent, columns));
          return SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, row) => Padding(
                padding: const EdgeInsets.only(bottom: CardTileRow.defaultSpacing),
                child: CardTileRow(
                  columns: columns,
                  height: height,
                  children: [
                    for (var i = row * columns; i < itemCount && i < (row + 1) * columns; i++) tileBuilder(context, i),
                  ],
                ),
              ),
              childCount: (itemCount + columns - 1) ~/ columns,
              addAutomaticKeepAlives: false,
            ),
          );
        },
      ),
    );
  }
}
