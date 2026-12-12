import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/learning_languages_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_action_row.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The profile page while the account is still being restored: the same
/// header, buttons and cards as the loaded page, with pulsing stand-ins for
/// what is not known yet, so nothing moves when it arrives.
class ProfileLoadingContent extends StatelessWidget {
  const ProfileLoadingContent({super.key});

  static const keyName = 'profile-loading-placeholder';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        ScreenHeader(
          title: l10n.navProfile,
          description: l10n.profileScreenDescription,
          icon: Icons.person_rounded,
        ),
        const SizedBox(height: 16),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: IgnorePointer(
            child: Column(
              key: ValueKey<String>(keyName),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ProfileActionRow(),
                SizedBox(height: 12),
                _HeaderCardPlaceholder(),
                SizedBox(height: 16),
                LearningLanguagesCard(entries: [], isLoading: true),
                SizedBox(height: 16),
                ExerciseCalendarCard(
                  userId: 0,
                  dailyGoal: 10,
                  maxBins: 20,
                  maxMonthsPerRow: 6,
                  horizontalMargin: 0,
                  isLoading: true,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// [ProfileHeaderCard]'s chrome and line heights with pulsing avatar and names.
class _HeaderCardPlaceholder extends StatelessWidget {
  const _HeaderCardPlaceholder();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    double lineHeight(TextStyle? style) =>
        (style?.fontSize ?? 14) * (style?.height ?? 1.2);
    Widget line(TextStyle? style, double width) => SizedBox(
          height: lineHeight(style),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ProfileInPlacePlaceholder(
              width: width,
              height: (style?.fontSize ?? 14) * 0.8,
            ),
          ),
        );
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Row(
          children: [
            const ProfileInPlacePlaceholder.circle(size: 48),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  line(theme.textTheme.headlineSmall, 140),
                  const SizedBox(height: 4),
                  line(theme.textTheme.bodyMedium, 96),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
