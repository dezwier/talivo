import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One line under the header of a new learner's first lesson (FirstLesson), on its first card.
class FirstLessonIntro extends StatelessWidget {
  const FirstLessonIntro({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
      child: Text(
        AppLocalizations.of(context)!.learnFirstLessonIntro,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          fontSize: AppTypography.scaleFontSize(14),
          height: 1.35,
        ),
      ),
    );
  }
}
