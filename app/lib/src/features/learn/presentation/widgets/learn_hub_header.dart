import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

export 'package:archipelago/src/common_widgets/hub_greeting.dart'
    show cardsHubGreetingLabel, cardsHubIntroSubtitle, courseHubIntroSubtitle;

/// Learn hub greeting (time of day, learning language) with the Tips control.
class LearnHubHeader extends StatelessWidget {
  const LearnHubHeader({
    super.key,
    this.showGreeting = true,
    this.onTipsPressed,
    this.tipsTooltip,
    this.now,
    this.languageNameOverride,
    this.languageCodeOverride,
  });

  final bool showGreeting;
  final VoidCallback? onTipsPressed;
  final String? tipsTooltip;
  final DateTime? now;
  final String? languageNameOverride;
  final String? languageCodeOverride;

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
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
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
