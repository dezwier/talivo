import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The top of a theory card's front: a band in the card's topic colour (or its image, covering the
/// band), a small label with the topic and the level ("Sounds · A1"), and the card's key in big type
/// (`č = ch`). An old card without a key shows its title there instead ([showsTitle]).
class TheoryCardHero extends StatelessWidget {
  const TheoryCardHero({super.key, required this.card});

  final TheoryCard card;

  static const heroKey = 'theory-card-hero';
  static const bandKey = 'theory-card-hero-band';
  static const keyTextKey = 'theory-card-hero-key';
  static const pillKey = 'theory-card-hero-pill';

  static const plainHeight = 150.0;
  static const imageHeight = 190.0;

  /// Whether the hero holds the card's title (it has no key), so the body starts with the rule.
  static bool showsTitle(TheoryCard card) => card.content.key == null && card.content.title.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = TheoryCardTopic.ofCard(card).colors(theme.brightness);
    final imageUrl = card.imageUrl;
    final pill = _TopicPill(card: card, ink: colors.ink);
    final Widget band;
    if (imageUrl == null) {
      band = Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            pill,
            const Spacer(),
            _BigText(content: card.content, ink: colors.ink, onImage: false),
          ],
        ),
      );
    } else {
      band = Stack(
        fit: StackFit.expand,
        children: [
          TheoryCardImage(url: imageUrl),
          Positioned(left: 14, top: 14, child: pill),
          Positioned(
            left: 14,
            right: 14,
            bottom: 12,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                  child: _BigText(content: card.content, ink: colors.ink, onImage: true),
                ),
              ),
            ),
          ),
        ],
      );
    }
    return SizedBox(
      key: const ValueKey<String>(heroKey),
      height: imageUrl == null ? plainHeight : imageHeight,
      child: Container(
        key: const ValueKey<String>(bandKey),
        decoration: BoxDecoration(color: colors.tint),
        child: band,
      ),
    );
  }
}

/// "Sounds · A1" on the card's surface colour.
class _TopicPill extends StatelessWidget {
  const _TopicPill({required this.card, required this.ink});

  final TheoryCard card;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final topic = TheoryCardTopic.ofCard(card).label(AppLocalizations.of(context)!);
    final cefr = card.cefr.trim();
    return Container(
      key: const ValueKey<String>(TheoryCardHero.pillKey),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        cefr.isEmpty ? topic : '$topic · $cefr',
        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: ink, letterSpacing: 0.2),
      ),
    );
  }
}

/// The key on one line, shrunk to fit; or, on an old card, the title over up to three lines.
class _BigText extends StatelessWidget {
  const _BigText({required this.content, required this.ink, required this.onImage});

  final TheoryContent content;
  final Color ink;
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final key = content.key;
    if (key != null) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          key,
          key: const ValueKey<String>(TheoryCardHero.keyTextKey),
          maxLines: 1,
          style: TextStyle(fontSize: onImage ? 30 : 40, fontWeight: FontWeight.w600, height: 1.15, color: ink),
        ),
      );
    }
    if (content.title.isEmpty) return const SizedBox.shrink();
    return Text(
      content.title.replaceAll('`', ''),
      key: const ValueKey<String>(TheoryCardHero.keyTextKey),
      maxLines: onImage ? 2 : 3,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: onImage ? 20 : 26, fontWeight: FontWeight.w700, height: 1.15, color: ink),
    );
  }
}
