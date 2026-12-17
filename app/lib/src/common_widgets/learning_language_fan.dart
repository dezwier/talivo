import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// The bottom bar's language picker on a phone, as a speed dial: the flag item ([anchor], in
/// global coordinates) turns into a close button and the learning languages spring up above it
/// as round flags with their names, the current one nearest; "All languages" on top asks for the
/// full list. Returns the code picked, [LearningLanguageFan.allLanguages], or null when dismissed.
Future<String?> showLearningLanguageFan(
  BuildContext context, {
  required Rect anchor,
  required List<Language> languages,
  String? selectedCode,
}) {
  HapticFeedback.selectionClick();
  return Navigator.of(context).push<String>(
    PageRouteBuilder<String>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, animation, __) => LearningLanguageFan(
        animation: animation,
        anchor: anchor,
        languages: languages,
        selectedCode: selectedCode,
      ),
    ),
  );
}

class LearningLanguageFan extends StatelessWidget {
  const LearningLanguageFan({
    super.key,
    required this.animation,
    required this.anchor,
    required this.languages,
    this.selectedCode,
  });

  /// What the fan returns when "All languages" is tapped.
  static const allLanguages = '*';

  static const fanKey = 'learning-language-fan';
  static const allKey = 'learning-language-fan-all';
  static const closeKey = 'learning-language-fan-close';

  static String rowKey(String code) => 'learning-language-fan-$code';

  /// The diameter of a round flag.
  static const flagSize = 50.0;

  final Animation<double> animation;
  final Rect anchor;

  /// The languages to fan out, nearest the flag first.
  final List<Language> languages;
  final String? selectedCode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final screen = MediaQuery.sizeOf(context);
    final scheme = Theme.of(context).colorScheme;
    final count = languages.length + 1;

    // From the flag upwards: the languages, then "All languages".
    final chips = <Widget>[
      for (var i = 0; i < languages.length; i++)
        _staggered(
          index: i,
          count: count,
          child: _FanChip(
            key: ValueKey<String>(rowKey(languages[i].code)),
            label: getLanguageDisplayName(context, languages[i]),
            selected: languages[i].code == selectedCode,
            onTap: () => Navigator.of(context).pop(languages[i].code),
            badge: _RoundFlag(code: languages[i].code),
          ),
        ),
      _staggered(
        index: languages.length,
        count: count,
        child: _FanChip(
          key: const ValueKey<String>(allKey),
          label: l10n.leaderboardFilterAllLanguages,
          onTap: () => Navigator.of(context).pop(allLanguages),
          badge: _RoundIcon(icon: Icons.travel_explore_rounded, color: scheme.primary),
        ),
      ),
    ];

    return Material(
      key: const ValueKey<String>(fanKey),
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: AnimatedBuilder(
                animation: animation,
                builder: (context, _) {
                  final t = Curves.easeOut.transform(animation.value);
                  return BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8 * t, sigmaY: 8 * t),
                    child: ColoredBox(color: Colors.black.withValues(alpha: 0.38 * t)),
                  );
                },
              ),
            ),
          ),
          Positioned(
            right: math.max(8, screen.width - anchor.center.dx - flagSize / 2),
            bottom: screen.height - (anchor.center.dy - 24) + 6,  // above the close button
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final chip in chips.reversed)
                  Padding(padding: const EdgeInsets.only(top: 12), child: chip),
              ],
            ),
          ),
          Positioned(
            left: anchor.center.dx - 24,
            top: anchor.center.dy - 24,
            child: _CloseButton(animation: animation),
          ),
        ],
      ),
    );
  }

  /// Chip [index] (0 nearest the flag) rises from the flag a little after the one below it.
  Widget _staggered({required int index, required int count, required Widget child}) {
    final step = 0.32 / math.max(1, count - 1);
    final start = math.min(index * step, 0.32);
    final curve = CurvedAnimation(
      parent: animation,
      curve: Interval(start, math.min(1, start + 0.68), curve: Curves.easeOutBack),
      reverseCurve: Curves.easeIn,
    );
    return AnimatedBuilder(
      animation: curve,
      child: child,
      builder: (context, child) {
        final t = curve.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - t) * (24.0 + index * 14)),
            child: Transform.scale(
              scale: 0.55 + 0.45 * t,
              alignment: Alignment.centerRight,
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// A name label and a round badge, the badge on the right above the flag item.
class _FanChip extends StatelessWidget {
  const _FanChip({
    super.key,
    required this.label,
    required this.badge,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final Widget badge;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ring = selected ? scheme.primary : Colors.white;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: selected ? scheme.primary : scheme.surface,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [
                BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4)),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: selected ? scheme.onPrimary : scheme.onSurface,
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.check_rounded, size: 16, color: scheme.onPrimary),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: LearningLanguageFan.flagSize,
            height: LearningLanguageFan.flagSize,
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              color: ring,
              shape: BoxShape.circle,
              boxShadow: const [
                BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 5)),
              ],
            ),
            child: ClipOval(child: badge),
          ),
        ],
      ),
    );
  }
}

/// A flag filling a circle.
class _RoundFlag extends StatelessWidget {
  const _RoundFlag({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: FittedBox(
        fit: BoxFit.cover,
        child: LanguageFlagWidget(languageCode: code, size: LearningLanguageFan.flagSize * 1.5),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: color,
      child: Icon(icon, color: Colors.white, size: 24),
    );
  }
}

/// Where the flag item was: a round close button that turns in as the fan opens.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
    return GestureDetector(
      key: const ValueKey<String>(LearningLanguageFan.closeKey),
      onTap: () => Navigator.of(context).pop(),
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, child) => Transform.rotate(
          angle: (1 - curve.value) * -math.pi / 2,
          child: Transform.scale(scale: 0.6 + 0.4 * curve.value, child: child),
        ),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: scheme.surface,
            shape: BoxShape.circle,
            boxShadow: const [
              BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 4)),
            ],
          ),
          child: Icon(Icons.close_rounded, color: scheme.onSurface),
        ),
      ),
    );
  }
}
