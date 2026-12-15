import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Two tilted flashcards on the language onboarding screen: the language the
/// user speaks, an arrow, and the one they will learn (a "?" until chosen).
class LanguagePairHero extends StatelessWidget {
  const LanguagePairHero({
    super.key,
    required this.native,
    required this.learning,
  });

  final Language? native;
  final Language? learning;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 150,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _LanguageCard(language: native, angle: -0.07),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Icon(
              Icons.arrow_forward_rounded,
              size: 28,
              color: scheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
          _LanguageCard(language: learning, angle: 0.07),
        ],
      ),
    );
  }
}

class _LanguageCard extends StatelessWidget {
  const _LanguageCard({required this.language, required this.angle});

  final Language? language;
  final double angle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final lang = language;
    return Transform.rotate(
      angle: angle,
      child: AnimatedSwitcher(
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
          height: 132,
          decoration: BoxDecoration(
            color: lang == null
                ? scheme.surface.withValues(alpha: isLight ? 0.6 : 0.3)
                : scheme.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color:
                  scheme.outline.withValues(alpha: lang == null ? 0.35 : 0.15),
            ),
            boxShadow: lang == null
                ? null
                : [
                    BoxShadow(
                      color:
                          Colors.black.withValues(alpha: isLight ? 0.08 : 0.3),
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
                    const SizedBox(height: 14),
                    Text(
                      getLanguageDisplayName(context, lang),
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppTypography.wordFontFamily,
                        fontSize: 17,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
