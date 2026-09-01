import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

enum CardsHubTab { learn, myCards }

/// Olive green for the selected Learn / My cards segment.
const Color kCardsHubToggleGreen = Color(0xFF607D5B);

/// Time-of-day greeting for the Cards hub header.
String cardsHubGreetingLabel(AppLocalizations l10n, [DateTime? now]) {
  final hour = (now ?? DateTime.now()).hour;
  if (hour >= 5 && hour < 12) return l10n.cardsGreetingMorning;
  if (hour >= 12 && hour < 18) return l10n.cardsGreetingAfternoon;
  return l10n.cardsGreetingEvening;
}

/// Localized "Keep your {language} moving" line for the Cards hub.
String cardsHubKeepMovingLabel(
  AppLocalizations l10n,
  String? languageName,
) {
  final name = languageName?.trim();
  if (name == null || name.isEmpty) return l10n.cardsKeepMovingGeneric;
  return l10n.cardsKeepMoving(name);
}

/// Cards title, Learn / My cards toggle, and optional Learn-tab greeting.
class CardsHubHeader extends StatelessWidget {
  const CardsHubHeader({
    super.key,
    required this.selected,
    required this.onChanged,
    this.showGreeting = true,
    this.onTipsPressed,
    this.tipsTooltip,
    this.now,
    this.languageNameOverride,
    this.languageCodeOverride,
  });

  final CardsHubTab selected;
  final ValueChanged<CardsHubTab> onChanged;
  final bool showGreeting;
  final VoidCallback? onTipsPressed;
  final String? tipsTooltip;
  final DateTime? now;
  final String? languageNameOverride;
  final String? languageCodeOverride;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final languageName = languageNameOverride ?? _learningLanguageName(context);
    final languageCode = languageCodeOverride ?? _learningLanguageCode(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, showGreeting ? 10 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.view_carousel_rounded,
                size: 20,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.navCards,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              if (onTipsPressed != null)
                TipsBadgeButton(
                  onPressed: onTipsPressed!,
                  tooltip: tipsTooltip ?? l10n.learnHowToUseLearn,
                ),
            ],
          ),
          const SizedBox(height: 12),
          CardsHubTabBar(
            selected: selected,
            onChanged: onChanged,
          ),
          if (showGreeting) ...[
            const SizedBox(height: 20),
            Text(
              cardsHubGreetingLabel(l10n, now),
              style: TextStyle(
                fontSize: AppTypography.scaleFontSize(18),
                fontWeight: FontWeight.w600,
                letterSpacing: -0.15,
                height: 1.2,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                if (languageCode != null && languageCode.isNotEmpty) ...[
                  LanguageFlagWidget(languageCode: languageCode, size: 16),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    cardsHubKeepMovingLabel(l10n, languageName),
                    style: TextStyle(
                      fontSize: AppTypography.scaleFontSize(13),
                      fontWeight: FontWeight.w400,
                      height: 1.25,
                      color: colorScheme.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String? _learningLanguageCode(BuildContext context) {
    final code =
        context.watch<AuthProvider>().currentUser?.langLearning?.trim();
    if (code == null || code.isEmpty) return null;
    return code.toLowerCase();
  }

  String? _learningLanguageName(BuildContext context) {
    final code = _learningLanguageCode(context);
    if (code == null) return null;
    final languages = context.watch<LanguagesProvider>().languages;
    Language? match;
    for (final language in languages) {
      if (language.code == code) {
        match = language;
        break;
      }
    }
    match ??= Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
    );
    return getLanguageDisplayName(context, match);
  }
}

/// Olive-green Learn / My cards segmented toggle.
class CardsHubTabBar extends StatelessWidget {
  const CardsHubTabBar({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final CardsHubTab selected;
  final ValueChanged<CardsHubTab> onChanged;

  static const height = 46.0;
  static const _inset = 3.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final track = colorScheme.brightness == Brightness.dark
        ? colorScheme.surfaceContainerHighest
        : Colors.white;
    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: track,
          borderRadius: BorderRadius.circular(height / 2),
          border: Border.all(
            color: const Color(0xFFD6D3CC),
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(_inset),
          child: Row(
            children: [
              Expanded(
                child: _CardsHubToggleSegment(
                  segmentKey: const ValueKey<String>('cards-hub-tab-learn'),
                  label: l10n.navLearn,
                  selected: selected == CardsHubTab.learn,
                  onPressed: () => onChanged(CardsHubTab.learn),
                ),
              ),
              Expanded(
                child: _CardsHubToggleSegment(
                  segmentKey: const ValueKey<String>('cards-hub-tab-my-cards'),
                  label: l10n.cardsMyCards,
                  selected: selected == CardsHubTab.myCards,
                  onPressed: () => onChanged(CardsHubTab.myCards),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardsHubToggleSegment extends StatelessWidget {
  const _CardsHubToggleSegment({
    required this.segmentKey,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final Key segmentKey;
  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final foreground = selected ? Colors.white : const Color(0xFF6E6A64);
    return Semantics(
      key: segmentKey,
      container: true,
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onPressed,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? kCardsHubToggleGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(16),
              fontWeight: FontWeight.w600,
              height: 1.1,
              color: selected
                  ? Colors.white
                  : foreground.withValues(
                      alpha:
                          colorScheme.brightness == Brightness.dark ? 0.78 : 1,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
