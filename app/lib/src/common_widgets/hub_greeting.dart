import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Time-of-day greeting shared by Cards, Course, and Talks hubs.
String cardsHubGreetingLabel(AppLocalizations l10n, [DateTime? now]) {
  final hour = (now ?? DateTime.now()).hour;
  if (hour >= 5 && hour < 12) return l10n.cardsGreetingMorning;
  if (hour >= 12 && hour < 18) return l10n.cardsGreetingAfternoon;
  return l10n.cardsGreetingEvening;
}

String cardsHubIntroSubtitle(AppLocalizations l10n, String? languageName) {
  final name = languageName?.trim();
  if (name == null || name.isEmpty) return l10n.cardsHubIntroGeneric;
  return l10n.cardsHubIntro(name);
}

String courseHubIntroSubtitle(AppLocalizations l10n, String? languageName) {
  final name = languageName?.trim();
  if (name == null || name.isEmpty) return l10n.courseHubIntroGeneric;
  return l10n.courseHubIntro(name);
}

String talksHubIntroSubtitle(AppLocalizations l10n, String? languageName) {
  final name = languageName?.trim();
  if (name == null || name.isEmpty) return l10n.talksHubIntroGeneric;
  return l10n.talksHubIntro(name);
}

/// Time-of-day greeting plus a hub-specific subtitle (with learning-language flag).
class HubGreeting extends StatelessWidget {
  const HubGreeting({
    super.key,
    required this.subtitle,
    this.now,
    this.languageCode,
    this.prominent = false,
    this.trailing,
  });

  final String subtitle;
  final DateTime? now;
  final String? languageCode;

  /// Talks-style title: larger, bolder headline over a card.
  final bool prominent;

  /// Typically [TipsBadgeButton], shown to the right of the greeting title.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final titleStyle = prominent
        ? theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)
        : TextStyle(
            fontSize: AppTypography.scaleFontSize(18),
            fontWeight: FontWeight.w600,
            letterSpacing: -0.15,
            height: 1.2,
            color: colorScheme.onSurface,
          );
    final subtitleStyle = prominent
        ? theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          )
        : TextStyle(
            fontSize: AppTypography.scaleFontSize(13),
            fontWeight: FontWeight.w400,
            height: 1.25,
            color: colorScheme.onSurface.withValues(alpha: 0.55),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                cardsHubGreetingLabel(l10n, now),
                style: titleStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ],
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            if (languageCode != null && languageCode!.isNotEmpty) ...[
              LanguageFlagWidget(languageCode: languageCode!, size: 16),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(subtitle, style: subtitleStyle),
            ),
          ],
        ),
      ],
    );
  }
}
