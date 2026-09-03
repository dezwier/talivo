import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Stable profile layout shown before auth/user data is ready.
class ProfileLoadingContent extends StatelessWidget {
  const ProfileLoadingContent({super.key});

  static const keyName = 'profile-loading-placeholder';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;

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
          child: LearnPulsingPlaceholder(
            builder: (context, fill) {
              return Column(
                key: const ValueKey<String>(keyName),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        for (var i = 0; i < 3; i++)
                          Expanded(
                            child: Center(
                              child: learnPlaceholderBone(
                                fill,
                                width: 72,
                                height: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  pulsingHubCard(
                    scheme: scheme,
                    child: Row(
                      children: [
                        learnPlaceholderBone(
                          fill,
                          width: 48,
                          height: 48,
                          radius: 24,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              learnPlaceholderBone(fill,
                                  width: 140, height: 18),
                              const SizedBox(height: 8),
                              learnPlaceholderBone(fill, width: 88, height: 12),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  pulsingHubCard(
                    scheme: scheme,
                    height: 60,
                    padding: EdgeInsets.zero,
                    child: Row(
                      children: [
                        const SizedBox(width: 16),
                        learnPlaceholderBone(
                          fill,
                          width: 50,
                          height: 50,
                          radius: 25,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Row(
                            children: [
                              for (var i = 0; i < 4; i++)
                                Expanded(
                                  child: Center(
                                    child: learnPlaceholderBone(
                                      fill,
                                      width: 28,
                                      height: 14,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  pulsingHubCard(
                    scheme: scheme,
                    height: 220,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            learnPlaceholderBone(fill, width: 96, height: 14),
                            const Spacer(),
                            learnPlaceholderBone(
                              fill,
                              width: 72,
                              height: 22,
                              radius: 8,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var week = 0; week < 12; week++) ...[
                                if (week > 0) const SizedBox(width: 4),
                                Expanded(
                                  child: Column(
                                    children: [
                                      for (var day = 0; day < 7; day++) ...[
                                        if (day > 0) const SizedBox(height: 4),
                                        Expanded(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: fill,
                                              borderRadius:
                                                  BorderRadius.circular(3),
                                            ),
                                            child: const SizedBox.expand(),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
