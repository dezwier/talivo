import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Icon-only header chip that confirms onboarding a newer catalog generation.
class CourseCatalogUpdateChip extends StatelessWidget {
  const CourseCatalogUpdateChip({
    super.key,
    required this.onConfirmed,
  });

  final Future<void> Function() onConfirmed;

  Future<void> _confirm(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.courseCatalogUpdateTitle),
        content: Text(l10n.courseCatalogUpdateMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.courseCatalogUpdateConfirm),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onConfirmed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return HeaderChipButton(
      icon: Icons.update_rounded,
      onPressed: () {
        _confirm(context);
      },
      tooltip: l10n.courseCatalogUpdateTooltip,
    );
  }
}
