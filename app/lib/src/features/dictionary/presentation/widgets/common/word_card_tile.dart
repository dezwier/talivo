import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// A word or a sentence as a small card of the Cards grid ([CardTile]): its picture with the text
/// on its foot, nothing else. A word takes two lines at most, a sentence three. The front is in the learning language and the back in the native one; in the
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
    this.kind,
  });

  final PairedDictionaryItem item;
  final String? nativeLanguage;
  final String? learningLanguage;
  final VoidCallback? onTap;
  final bool test;

  /// The kind to lay the text out for, where it is not the [item]'s own.
  final CardKind? kind;

  CardKind get _kind => kind ?? item.kind;

  /// The dark shade at the picture's foot, under the lines of the text.
  static const _shadeHeight = 64.0;
  static const _sentenceShadeHeight = 84.0;

  /// Lines of text on a card: a sentence gets one more than a word.
  static int maxLinesFor(CardKind kind) => kind == CardKind.sentences ? 3 : 2;

  /// Cards a row across [width]: three or more words, two or more sentences (they are wider, for
  /// the longer text).
  static int columnsFor(double width, CardKind kind) =>
      kind == CardKind.sentences ? math.max(2, (width / 285).floor()) : CardTileRow.columnsFor(width);

  /// A tile's height in a cell [cellWidth] wide: the square picture.
  static double heightFor(double cellWidth) => cellWidth;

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
    final word = card?.translation.trim() ?? '';
    return Stack(
      key: card == null ? null : faceKey(card.languageCode),
      fit: StackFit.expand,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => IgnorePointer(
            child: ConceptImageWidget(item: item, edgeToEdge: true, size: constraints.maxWidth),
          ),
        ),
        // The word on the picture's foot, white on a shade that darkens whatever is under it.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: FractionallySizedBox(
            widthFactor: 1,
            child: SizedBox(
              height: _kind == CardKind.sentences ? _sentenceShadeHeight : _shadeHeight,
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x8C000000), Color(0xD9000000)],
                    stops: [0, 0.45, 1],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          bottom: 7,
          child: Text(
            word.isEmpty ? '—' : word,
            maxLines: maxLinesFor(_kind),
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontFamily: AppTypography.wordFontFamily,
              fontWeight: FontWeight.w700,
              height: 1.15,
              color: Colors.white,
              shadows: const [Shadow(color: Color(0x99000000), blurRadius: 4, offset: Offset(0, 1))],
            ),
          ),
        ),
      ],
    );
  }
}

/// The Words or Phrases grid as a sliver: [itemCount] small cards in rows ([CardTileRow]) as wide
/// as their [kind] asks, each built by [tileBuilder] as its row comes into view.
class WordCardGridSliver extends StatelessWidget {
  const WordCardGridSliver({
    super.key,
    required this.itemCount,
    required this.tileBuilder,
    this.kind = CardKind.words,
  });

  final CardKind kind;
  final int itemCount;
  final IndexedWidgetBuilder tileBuilder;

  static const padding = EdgeInsets.fromLTRB(16, 16, 16, 0);

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: padding,
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = WordCardTile.columnsFor(constraints.crossAxisExtent, kind);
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
