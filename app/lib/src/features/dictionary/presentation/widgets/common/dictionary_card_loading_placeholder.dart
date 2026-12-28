import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart' show PulsePlaceholder;

import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Placeholder small cards for the Words or Phrases grid while its first page loads: the grid's own cells
/// ([WordCardGridSliver]), pulsing.
class DictionaryCardsLoadingSliver extends StatelessWidget {
  const DictionaryCardsLoadingSliver({super.key, this.kind = CardKind.words});

  final CardKind kind;

  static const tileKey = 'dictionary-cards-loading-tile';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return WordCardGridSliver(
      kind: kind,
      // Enough to fill a tall phone; the grid is never scrolled to them.
      itemCount: 12,
      tileBuilder: (context, index) => ExcludeSemantics(
        child: PulsePlaceholder(
          key: const ValueKey<String>(tileKey),
          color: scheme.onSurface.withValues(alpha: 0.06),
          highlight: scheme.onSurface.withValues(alpha: 0.11),
          borderRadius: BorderRadius.circular(12),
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
