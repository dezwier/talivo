import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Cards-style Course title: icon, name, Tips.
class CourseTitleRow extends StatelessWidget {
  const CourseTitleRow({
    super.key,
    required this.onTipsPressed,
  });

  final VoidCallback onTipsPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.route_rounded,
          size: 20,
          color: colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ScreenTitleText(
            title: l10n.navCourse,
            brand: l10n.cefrTrackTheoryTitle,
          ),
        ),
        TipsBadgeButton(
          onPressed: onTipsPressed,
          tooltip: l10n.courseHowToUseCourse,
        ),
      ],
    );
  }
}
