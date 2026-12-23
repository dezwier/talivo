import 'package:flutter/material.dart';

import 'package:archipelago/src/features/membership/presentation/widgets/premium_colors.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class PremiumSectionTitle extends StatelessWidget {
  const PremiumSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 26, 4, 12),
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
      );
}

/// The way from A1 to C2: green where a free learner starts, gold what Premium opens.
class PremiumLevelPath extends StatelessWidget {
  const PremiumLevelPath({super.key, required this.freeLevels});

  final List<String> freeLevels;

  static const _levels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final (i, level) in _levels.indexed) ...[
              if (i > 0) const Expanded(child: SizedBox(height: 4, child: ColoredBox(color: PremiumColors.gold))),
              _stop(level),
            ],
          ],
        ),
        if (freeLevels.contains(_levels.first))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(l10n.premiumPathStart, style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }

  Widget _stop(String level) {
    final free = freeLevels.contains(level);
    return Container(
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: free ? PremiumColors.free : null,
        gradient: free ? null : PremiumColors.goldGradient,
      ),
      child: Text(
        level,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: free ? Colors.white : PremiumColors.onGold,
          fontSize: 14,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// What Premium gives, each with a picture; the Course first for who comes from the Course.
class PremiumBenefits extends StatelessWidget {
  const PremiumBenefits({super.key, this.theoryFirst = false});

  final bool theoryFirst;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final packs = _benefit(
      context,
      _icon(Icons.style_outlined, const Color(0xFF648457)),
      l10n.premiumBenefitPacks,
      l10n.premiumBenefitPacksBody,
    );
    final theory = _benefit(
      context,
      _icon(Icons.menu_book_rounded, const Color(0xFF4795BD)),
      l10n.premiumBenefitTheory,
      l10n.premiumBenefitTheoryBody,
    );
    return Column(
      children: [
        if (theoryFirst) ...[theory, packs] else ...[packs, theory],
        _benefit(
          context,
          Image.asset('assets/images/cards.png', fit: BoxFit.cover, cacheWidth: 200),
          l10n.premiumBenefitPrint,
          l10n.premiumBenefitPrintBody,
        ),
      ],
    );
  }

  static Widget _icon(IconData icon, Color color) => ColoredBox(
        color: color.withValues(alpha: 0.16),
        child: Icon(icon, size: 28, color: color),
      );

  Widget _benefit(BuildContext context, Widget picture, String title, String body) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(dimension: 52, child: picture),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(body, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How a free trial of [days] days goes: all open today, free to cancel until the day before the
/// last, then the first payment.
class PremiumTrialTimeline extends StatelessWidget {
  const PremiumTrialTimeline({super.key, required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Stack(
      children: [
        const Positioned(
          top: 14,
          left: 50,
          right: 50,
          height: 3,
          child: ColoredBox(color: PremiumColors.gold),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _step(context, const Icon(Icons.check_rounded, size: 18, color: PremiumColors.onGold), l10n.premiumTrialToday,
                l10n.premiumTrialTodayBody),
            _step(context, _number(days - 1), l10n.premiumTrialUntilDay(days - 1), l10n.premiumTrialUntilDayBody),
            _step(context, _number(days), l10n.premiumTrialEndDay(days), l10n.premiumTrialEndDayBody),
          ],
        ),
      ],
    );
  }

  static Widget _number(int n) => Text(
        '$n',
        textScaler: TextScaler.noScaling,
        style: const TextStyle(color: PremiumColors.onGold, fontWeight: FontWeight.w800, fontSize: 14),
      );

  Widget _step(BuildContext context, Widget mark, String title, String body) {
    final theme = Theme.of(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Column(
          children: [
            CircleAvatar(radius: 15.5, backgroundColor: PremiumColors.gold, child: mark),
            const SizedBox(height: 6),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(body, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// What no one pays for, under the comparison.
class PremiumAlwaysFree extends StatelessWidget {
  const PremiumAlwaysFree({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PremiumColors.free.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: '${l10n.premiumAlwaysFree}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: l10n.premiumAlwaysFreeList),
        ]),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
      ),
    );
  }
}
