import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Compact pill control used in Learn/Create headers to start the screen tutorial.
class TipsBadgeButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String? tooltip;

  const TipsBadgeButton({
    super.key,
    required this.onPressed,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context)!.commonTips;
    return HeaderChipButton(
      icon: Icons.lightbulb_outline,
      label: label,
      onPressed: onPressed,
      tooltip: tooltip ?? label,
    );
  }
}
