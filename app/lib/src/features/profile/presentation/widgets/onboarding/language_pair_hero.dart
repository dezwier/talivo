import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Two tilted flashcards on the language onboarding screen: the language the
/// user speaks, an arrow, and the one they will learn (a "?" until chosen).
/// A tap on a card is the screen's to answer ([onNativeTap], [onLearningTap]).
class LanguagePairHero extends StatelessWidget {
  const LanguagePairHero({
    super.key,
    required this.native,
    required this.learning,
    this.onNativeTap,
    this.onLearningTap,
  });

  final Language? native;
  final Language? learning;
  final VoidCallback? onNativeTap;
  final VoidCallback? onLearningTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 150,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _LanguageCard(language: native, angle: -0.07, onTap: onNativeTap),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 28,
              color: scheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
          _LanguageCard(language: learning, angle: 0.07, onTap: onLearningTap),
        ],
      ),
    );
  }
}

class _LanguageCard extends StatelessWidget {
  const _LanguageCard(
      {required this.language, required this.angle, this.onTap});

  final Language? language;
  final double angle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final lang = language;
    return Transform.rotate(
      angle: angle,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: _card(context, theme, scheme, isLight, lang),
      ),
    );
  }

  Widget _card(BuildContext context, ThemeData theme, ColorScheme scheme,
      bool isLight, Language? lang) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutBack,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0015)
            ..rotateY((1 - animation.value) * math.pi / 2),
          child: Opacity(
            opacity: animation.value.clamp(0.0, 1.0),
            child: child,
          ),
        ),
      ),
      child: Container(
        key: ValueKey(lang?.code),
        width: 112,
        height: 150,
        decoration: BoxDecoration(
          color: lang == null
              ? scheme.surface.withValues(alpha: isLight ? 0.6 : 0.3)
              : scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: scheme.outline.withValues(alpha: lang == null ? 0.35 : 0.15),
          ),
          boxShadow: lang == null
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.3),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        child: lang == null
            ? Center(
                child: Text(
                  '?',
                  style: TextStyle(
                    fontFamily: AppTypography.wordFontFamily,
                    fontSize: 52,
                    color: scheme.onSurface.withValues(alpha: 0.3),
                  ),
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  LanguageFlagWidget(languageCode: lang.code, size: 56),
                  const SizedBox(height: 12),
                  _LanguageName(name: getLanguageDisplayName(context, lang)),
                ],
              ),
      ),
    );
  }
}

/// The language's name under its flag, never broken inside a word: a variant in
/// brackets ("Arabic (Palestinian)") gets its own smaller line, and a word too
/// wide for the card shrinks the text until it fits whole.
class _LanguageName extends StatelessWidget {
  const _LanguageName({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final open = name.indexOf(' (');
    final main = open > 0 ? name.substring(0, open) : name;
    final variant = open > 0 ? name.substring(open + 1) : null;
    final style = TextStyle(
      fontFamily: AppTypography.wordFontFamily,
      fontSize: 17,
      height: 1.1,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final scaler = MediaQuery.textScalerOf(context);
        // Measure with what Text draws: the ambient style (letter spacing) merged in.
        final ambient = DefaultTextStyle.of(context).style;
        TextStyle fitted(TextStyle base, String text) {
          final size =
              _sizeForWholeWords(text, ambient.merge(base), width, scaler);
          return base.copyWith(fontSize: size);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              main,
              maxLines: variant == null ? 3 : 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: fitted(style, main),
            ),
            if (variant != null)
              Text(
                variant,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: fitted(
                  style.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface.withValues(alpha: 0.6),
                  ),
                  variant,
                ),
              ),
          ],
        );
      },
    );
  }

  /// The largest size up to the style's own (down to 10) at which every word of
  /// [text] fits on one line of [width].
  static double _sizeForWholeWords(
    String text,
    TextStyle style,
    double width,
    TextScaler scaler,
  ) {
    final base = style.fontSize ?? 17;
    var widest = 0.0;
    for (final word in text.split(' ')) {
      if (word.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    if (widest <= width || widest == 0) return base;
    return (base * width / widest * 0.97).clamp(10.0, base);
  }
}
