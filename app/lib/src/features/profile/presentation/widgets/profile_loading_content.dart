import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Stable profile layout shown before auth/user data is ready.
class ProfileLoadingContent extends StatelessWidget {
  const ProfileLoadingContent({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final outline =
        Theme.of(context).colorScheme.outline.withValues(alpha: 0.2);
    final surface = Theme.of(context).colorScheme.surface;

    Widget card({required Widget child, EdgeInsetsGeometry? padding}) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: outline, width: 1),
        ),
        child: Padding(
          padding: padding ?? const EdgeInsets.all(16),
          child: child,
        ),
      );
    }

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        ScreenHeader(
          title: l10n.navProfile,
          description: l10n.profileScreenDescription,
          icon: Icons.person_rounded,
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(
                height: 36,
                child: Row(
                  children: [
                    Expanded(
                        child: Center(
                            child: ProfileInPlacePlaceholder(
                                width: 72, height: 12))),
                    Expanded(
                        child: Center(
                            child: ProfileInPlacePlaceholder(
                                width: 72, height: 12))),
                    Expanded(
                        child: Center(
                            child: ProfileInPlacePlaceholder(
                                width: 72, height: 12))),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              card(
                child: const Row(
                  children: [
                    ProfileInPlacePlaceholder.circle(size: 48),
                    SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ProfileInPlacePlaceholder(width: 140, height: 18),
                          SizedBox(height: 8),
                          ProfileInPlacePlaceholder(width: 88, height: 12),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              card(
                padding: EdgeInsets.zero,
                child: const SizedBox(
                  height: 60,
                  child: Row(
                    children: [
                      SizedBox(width: 16),
                      ProfileInPlacePlaceholder.circle(size: 50),
                      SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              Expanded(
                                  child: Center(
                                      child: ProfileInPlacePlaceholder(
                                          width: 28, height: 14))),
                              Expanded(
                                  child: Center(
                                      child: ProfileInPlacePlaceholder(
                                          width: 28, height: 14))),
                              Expanded(
                                  child: Center(
                                      child: ProfileInPlacePlaceholder(
                                          width: 28, height: 14))),
                              Expanded(
                                  child: Center(
                                      child: ProfileInPlacePlaceholder(
                                          width: 28, height: 14))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ExerciseCalendarCard(
                userId: 0,
                dailyGoal: 10,
                showDailyGoalSelector: false,
                horizontalMargin: 0,
                maxMonthsPerRow: 6,
                practiceDaily: PracticeDaily(languageData: const []),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
