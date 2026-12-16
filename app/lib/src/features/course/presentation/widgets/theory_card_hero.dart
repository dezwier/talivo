import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_art.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The top of a theory card's front: the card's image covering a band, or, without one (or when it
/// does not load), the card's art ([TheoryCardArt]); on it a small label with the topic and the
/// level ("Sounds · A1") and the card's key (`č = ch`) on a label of the card's surface colour. An
/// old card without a key shows its title there instead ([showsTitle]).
///
/// [TheoryCardHero.back] is the examples side's shorter band: the art, "Examples" and the key.
class TheoryCardHero extends StatelessWidget {
  const TheoryCardHero({super.key, required this.card}) : _back = false;

  const TheoryCardHero.back({super.key, required this.card}) : _back = true;

  final TheoryCard card;
  final bool _back;

  static const heroKey = 'theory-card-hero';
  static const backHeroKey = 'theory-card-back-hero';
  static const artKey = 'theory-card-hero-art';
  static const keyTextKey = 'theory-card-hero-key';
  static const keyLabelKey = 'theory-card-hero-key-label';
  static const pillKey = 'theory-card-hero-pill';

  static const height = 180.0;
  static const backHeight = 112.0;

  /// Whether the hero holds the card's title (it has no key), so the body starts with the rule.
  static bool showsTitle(TheoryCard card) => card.content.key == null && card.content.title.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final topic = TheoryCardTopic.ofCard(card);
    final ink = topic.ink(theme.brightness);
    final cefr = card.cefr.trim();
    final label = topic.label(l10n);
    final imageUrl = _back ? null : card.imageUrl;
    final inset = _back ? 12.0 : 14.0;

    Widget dressed(Widget picture) => Stack(
          fit: StackFit.expand,
          children: [
            picture,
            Positioned(
              left: inset,
              top: inset,
              child: _Pill(text: _back ? l10n.theoryCardExamples : (cefr.isEmpty ? label : '$label · $cefr'), ink: ink),
            ),
            Positioned(
              left: inset,
              right: inset,
              bottom: _back ? 10 : 12,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: _KeyLabel(content: card.content, ink: ink, size: _back ? _BigSize.compact : _BigSize.big),
              ),
            ),
          ],
        );

    final art = TheoryCardArt(key: const ValueKey<String>(artKey), seed: card.id);
    return SizedBox(
      key: ValueKey<String>(_back ? backHeroKey : heroKey),
      height: _back ? backHeight : height,
      child: imageUrl == null
          ? dressed(art)
          : TheoryCardImage(url: imageUrl, wrap: (context, image) => dressed(image), onError: (context) => dressed(art)),
    );
  }
}

/// The key (or an old card's title) on a label of the card's surface colour.
class _KeyLabel extends StatelessWidget {
  const _KeyLabel({required this.content, required this.ink, required this.size});

  final TheoryContent content;
  final Color ink;
  final _BigSize size;

  @override
  Widget build(BuildContext context) {
    if (content.key == null && content.title.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      key: const ValueKey<String>(TheoryCardHero.keyLabelKey),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        child: _BigText(content: content, ink: ink, size: size),
      ),
    );
  }
}

/// "Sounds · A1" (or "Examples") on the card's surface colour.
class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.ink});

  final String text;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey<String>(TheoryCardHero.pillKey),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700, color: ink, letterSpacing: 0.2),
      ),
    );
  }
}

/// The key on the front's band and on the back's.
enum _BigSize {
  big(keySize: 30, titleSize: 20, titleLines: 2),
  compact(keySize: 22, titleSize: 16, titleLines: 1);

  const _BigSize({required this.keySize, required this.titleSize, required this.titleLines});

  final double keySize;
  final double titleSize;
  final int titleLines;
}

/// The key on one line, shrunk to fit; or, on an old card, the title over a few lines.
class _BigText extends StatelessWidget {
  const _BigText({required this.content, required this.ink, required this.size});

  final TheoryContent content;
  final Color ink;
  final _BigSize size;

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
          style: TextStyle(fontSize: size.keySize, fontWeight: FontWeight.w600, height: 1.15, color: ink),
        ),
      );
    }
    if (content.title.isEmpty) return const SizedBox.shrink();
    return Text(
      content.title.replaceAll('`', ''),
      key: const ValueKey<String>(TheoryCardHero.keyTextKey),
      maxLines: size.titleLines,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: size.titleSize, fontWeight: FontWeight.w700, height: 1.15, color: ink),
    );
  }
}
