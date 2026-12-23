import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/membership/data/pack_preview_service.dart';
import 'package:archipelago/src/features/membership/domain/premium_focus.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_colors.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The top of the Premium screen: the learner's next cards, or the level they are at the door of.
class PremiumHero extends StatelessWidget {
  const PremiumHero({
    super.key,
    required this.loading,
    this.preview,
    this.focus,
    this.language,
    this.member = false,
  });

  /// [preview] is on its way.
  final bool loading;
  final PackPreview? preview;
  final PremiumFocus? focus;

  /// The learning language, in the app's language.
  final String? language;

  /// They have Premium: nothing is waiting behind it.
  final bool member;

  static const _artHeight = 194.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final (title, highlight, subtitle) = _texts(l10n);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.25),
          radius: 0.95,
          colors: [PremiumColors.greenLight, PremiumColors.green, PremiumColors.greenDark],
          stops: [0, 0.55, 1],
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: Colors.white38, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 20),
          SizedBox(height: _artHeight, child: ExcludeSemantics(child: _art())),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              children: [
                Text.rich(
                  _highlighted(title, highlight),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: const Color(0xFFDFE8DF), height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _art() {
    final level = focus?.level;
    if (level != null) return Center(child: _Medal(level));
    if (loading) return const SizedBox.shrink();
    final cards = preview?.cards ?? const [];
    if (cards.isNotEmpty) return _CardFan(cards);
    final pack = focus?.pack;
    return Center(
      child: pack != null
          ? _Medal(pack)
          : Image.asset('assets/images/app_logo_mark_transparant.png', height: 110),
    );
  }

  /// Title, the part of it in gold, and the line under it.
  (String, String, String) _texts(AppLocalizations l10n) {
    final focus = this.focus;
    if (focus != null) {
      final finished = focus.finished;
      if (finished == null) return (l10n.premiumUnlock(focus.code), focus.code, l10n.premiumCardBody);
      final next = l10n.premiumHeroNext(focus.code);
      return ('${l10n.packFinishedTitle(finished)}\n$next', next, l10n.premiumHeroContinue);
    }
    final next = preview?.pack;
    final language = this.language;
    return (
      language == null ? 'Talivo Premium' : l10n.premiumHeroLearn(language),
      language ?? 'Premium',
      next == null || member ? l10n.premiumCardBody : l10n.premiumHeroWaiting(next),
    );
  }

  static TextSpan _highlighted(String text, String part) {
    final at = text.indexOf(part);
    if (at < 0) return TextSpan(text: text);
    return TextSpan(children: [
      TextSpan(text: text.substring(0, at)),
      TextSpan(text: part, style: const TextStyle(color: PremiumColors.gold)),
      TextSpan(text: text.substring(at + part.length)),
    ]);
  }
}

/// Runs its child from 0 to 1 once; at 1 at once for who wants no motion.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.builder});

  final Widget Function(double t) builder;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 650),
        curve: Curves.easeOutBack,
        builder: (context, t, _) => Opacity(opacity: t.clamp(0, 1), child: builder(t)),
      );
}

/// Up to three cards in a fan, the first in front; they open out as they come in.
class _CardFan extends StatelessWidget {
  const _CardFan(this.cards);

  final List<PackPreviewCard> cards;

  static const _angle = 16 * math.pi / 180;

  @override
  Widget build(BuildContext context) {
    // Back to front.
    final places = <(PackPreviewCard, double)>[
      if (cards.length > 1) (cards[1], -1),
      if (cards.length > 2) (cards[2], 1),
      (cards[0], 0),
    ];
    return _Entrance(
      builder: (t) => Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          for (final (card, side) in places)
            Transform.translate(
              offset: Offset(side * 58 * t, (1 - t) * 24 + side.abs() * 12),
              child: Transform.rotate(angle: side * _angle * t, child: _Card(card)),
            ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card(this.card);

  final PackPreviewCard card;

  @override
  Widget build(BuildContext context) {
    Widget line(String text, TextStyle style) => Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textScaler: TextScaler.noScaling, // part of the picture
          style: style,
        );
    return Container(
      width: 126,
      height: 172,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox.square(
              dimension: 110,
              child: Image.network(
                card.imageUrl,
                fit: BoxFit.cover,
                cacheWidth: 400,
                errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFFE9F0E5)),
                loadingBuilder: (_, child, progress) =>
                    progress == null ? child : const ColoredBox(color: Color(0xFFE9F0E5)),
              ),
            ),
          ),
          const Spacer(),
          line(card.term, const TextStyle(color: Color(0xFF1C1B1F), fontSize: 15, fontWeight: FontWeight.w700)),
          line(card.translation, const TextStyle(color: Color(0xFF6B6B6B), fontSize: 11.5)),
          const Spacer(),
        ],
      ),
    );
  }
}

/// A level or pack on a gold medal.
class _Medal extends StatelessWidget {
  const _Medal(this.code);

  final String code;

  @override
  Widget build(BuildContext context) => _Entrance(
        builder: (t) => Transform.scale(
          scale: 0.7 + 0.3 * t,
          child: Container(
            width: 140,
            height: 140,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(18),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: PremiumColors.goldGradient,
              boxShadow: [
                BoxShadow(color: Color(0x26E9BD55), spreadRadius: 10),
                BoxShadow(color: Color(0x66E9BD55), blurRadius: 48),
              ],
            ),
            child: FittedBox(
              child: Text(
                code,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(color: PremiumColors.onGold, fontSize: 56, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      );
}
