import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

export 'package:archipelago/src/common_widgets/hub_greeting.dart'
    show
        cardsHubGreetingLabel,
        cardsHubIntroSubtitle,
        courseHubIntroSubtitle,
        talksHubIntroSubtitle;

const String kCardsMyCardsBannerAsset =
    'assets/images/export_flashcards_banner.png';

/// Cards greeting, vocabulary track, and the My cards landscape card.
class CardsHubHeader extends StatelessWidget {
  const CardsHubHeader({
    super.key,
    required this.onShowCards,
    this.showGreeting = true,
    this.onTipsPressed,
    this.tipsTooltip,
    this.now,
    this.languageNameOverride,
    this.languageCodeOverride,
    this.trackSection,
    this.cardCountListenable,
  });

  final VoidCallback onShowCards;
  final bool showGreeting;
  final VoidCallback? onTipsPressed;
  final String? tipsTooltip;
  final DateTime? now;
  final String? languageNameOverride;
  final String? languageCodeOverride;

  /// Vocabulary CEFR track, shown under the greeting and above My cards.
  final Widget? trackSection;

  /// Optional filtered card count shown on the My cards card.
  final ValueListenable<int?>? cardCountListenable;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final languageName = languageNameOverride ?? _learningLanguageName(context);
    final languageCode = languageCodeOverride ?? _learningLanguageCode(context);
    final tips = onTipsPressed == null
        ? null
        : TipsBadgeButton(
            onPressed: onTipsPressed!,
            tooltip: tipsTooltip ?? l10n.learnHowToUseLearn,
          );
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, showGreeting ? 10 : 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showGreeting)
            HubGreeting(
              now: now,
              languageCode: languageCode,
              subtitle: cardsHubIntroSubtitle(l10n, languageName),
              trailing: tips,
            )
          else if (tips != null)
            Align(alignment: Alignment.centerRight, child: tips),
          if (trackSection != null) ...[
            SizedBox(height: showGreeting || tips != null ? 12 : 0),
            trackSection!,
            const SizedBox(height: 16),
          ] else
            SizedBox(height: showGreeting || tips != null ? 12 : 0),
          CardsHubMyCardsCard(
            onShowCards: onShowCards,
            cardCountListenable: cardCountListenable,
          ),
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

/// Landscape My cards card with the flashcard collage fading in from the right.
class CardsHubMyCardsCard extends StatelessWidget {
  const CardsHubMyCardsCard({
    super.key,
    required this.onShowCards,
    this.cardCountListenable,
  });

  final VoidCallback onShowCards;
  final ValueListenable<int?>? cardCountListenable;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const tint = LearnHubActionButton.reviewTint;
    final accent = courseHubAccent(tint, enabled: true, scheme: scheme);
    final titleColor = scheme.onSurface;
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      color: titleColor.withValues(alpha: 0.55),
      fontWeight: FontWeight.w500,
    );
    final subtitle = cardCountListenable == null
        ? Text(
            l10n.cardsMyCardsSubtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: subtitleStyle,
          )
        : ValueListenableBuilder<int?>(
            valueListenable: cardCountListenable!,
            builder: (context, count, _) {
              return Text(
                count == null
                    ? l10n.cardsMyCardsSubtitle
                    : l10n.cardsMyCardsCount(count),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: subtitleStyle,
              );
            },
          );

    return CourseHubLandscapeCard(
      tint: tint,
      imageAsset: kCardsMyCardsBannerAsset,
      imageAlignment: const Alignment(0.55, 0.0),
      tintImage: false,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.cardsMyCards,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.15,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 8),
          subtitle,
          const SizedBox(height: 14),
          CourseHubCtaButton(
            buttonKey: const ValueKey<String>('cards-hub-show-cards'),
            label: l10n.cardsShowCards,
            accent: accent,
            enabled: true,
            isStarting: false,
            onPressed: onShowCards,
            expanded: true,
            compact: true,
          ),
        ],
      ),
    );
  }
}

/// Title row for the My cards overlay: name, tips, and dismiss.
class CardsMyCardsTitleBar extends StatelessWidget {
  const CardsMyCardsTitleBar({
    super.key,
    required this.onDismiss,
    this.onTipsPressed,
    this.tipsTooltip,
  });

  final VoidCallback onDismiss;
  final VoidCallback? onTipsPressed;
  final String? tipsTooltip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: SizedBox(
        height: CircularHeaderActionButton.size,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              Icons.style_outlined,
              size: 20,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ScreenTitleText(title: l10n.cardsMyCards),
            ),
            if (onTipsPressed != null)
              TipsBadgeButton(
                onPressed: onTipsPressed!,
                tooltip: tipsTooltip ?? l10n.dictionaryHowToUseDictionary,
              ),
            if (onTipsPressed != null) const SizedBox(width: 8),
            CircularHeaderActionButton(
              key: const ValueKey<String>('cards-my-cards-dismiss'),
              icon: Icons.close_rounded,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }
}
