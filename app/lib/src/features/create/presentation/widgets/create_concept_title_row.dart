import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Title row for the create concept section: icon, "Create" title, and tips button.
class CreateConceptTitleRow extends StatelessWidget {
  final VoidCallback onStartTutorial;
  final VoidCallback? onDismiss;

  const CreateConceptTitleRow({
    super.key,
    required this.onStartTutorial,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.edit_outlined,
          size: 20,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Text(
          l10n.createCardTitle,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const Spacer(),
        TipsBadgeButton(
          onPressed: onStartTutorial,
          tooltip: l10n.createHowToCreateCard,
        ),
        if (onDismiss != null) ...[
          const SizedBox(width: 8),
          CircularHeaderActionButton(
            icon: Icons.close_rounded,
            onPressed: onDismiss,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          ),
        ],
      ],
    );
  }
}
