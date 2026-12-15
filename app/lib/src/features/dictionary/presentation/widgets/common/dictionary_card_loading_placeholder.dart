import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart' show PulsePlaceholder;

import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// Wide layouts show the cards in rows of this many.
const int kDictionaryWideCardColumns = 4;

/// A pulsing stand-in with the silhouette of a dictionary card (square picture
/// on top, the word and its line below), shown in place while cards load.
class DictionaryCardLoadingPlaceholder extends StatelessWidget {
  const DictionaryCardLoadingPlaceholder({super.key});

  static const double _radius = 16;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.onSurface.withValues(alpha: 0.06);
    final highlight = scheme.onSurface.withValues(alpha: 0.11);
    Widget bone(double widthFactor, double height) => FractionallySizedBox(
          widthFactor: widthFactor,
          child: SizedBox(
            height: height,
            child: PulsePlaceholder(
              color: base,
              highlight: highlight,
              borderRadius: BorderRadius.circular(height / 2),
            ),
          ),
        );

    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(_radius),
          boxShadow: dictionaryCardBoxShadow(),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_radius),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    PulsePlaceholder(
                      color: base,
                      highlight: highlight,
                      borderRadius: BorderRadius.zero,
                    ),
                    // The picture fades into the card, as on a real card.
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: 0.16,
                        widthFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                scheme.surface.withValues(alpha: 0),
                                scheme.surface,
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // The word, its pronunciation and the short description.
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  kDictionaryCardHorizontalMargin,
                  12,
                  kDictionaryCardHorizontalMargin,
                  24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    bone(0.5, 30),
                    const SizedBox(height: 12),
                    bone(0.3, 12),
                    const SizedBox(height: 22),
                    bone(0.58, 14),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder cards for the card list while its first page loads: the same
/// width, gutters and top inset as the cards that replace them.
class DictionaryCardsLoadingSliver extends StatelessWidget {
  const DictionaryCardsLoadingSliver({
    super.key,
    this.topPadding = EdgeInsets.zero,
    this.wide = false,
  });

  final EdgeInsets topPadding;

  /// Rows of [kDictionaryWideCardColumns], as the wide card list lays out.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final Widget row;
    if (wide) {
      row = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < kDictionaryWideCardColumns; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              const Expanded(child: DictionaryCardLoadingPlaceholder()),
            ],
          ],
        ),
      );
    } else {
      row = const Padding(
        padding: EdgeInsets.symmetric(
          horizontal: kDictionaryCardHorizontalMargin,
        ),
        child: DictionaryCardLoadingPlaceholder(),
      );
    }
    return SliverPadding(
      padding: topPadding,
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => Padding(
            padding: dictionaryCardRowPadding(),
            child: row,
          ),
          // Enough to fill a tall phone; the list is never scrolled to them.
          childCount: wide ? 1 : 3,
        ),
      ),
    );
  }
}

/// Fades the card list in when it first replaces the placeholders.
class DictionaryCardsFadeIn extends StatefulWidget {
  const DictionaryCardsFadeIn({super.key, required this.sliver});

  final Widget sliver;

  @override
  State<DictionaryCardsFadeIn> createState() => _DictionaryCardsFadeInState();
}

class _DictionaryCardsFadeInState extends State<DictionaryCardsFadeIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  )..forward();

  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOutCubic,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SliverFadeTransition(opacity: _opacity, sliver: widget.sliver);
  }
}
