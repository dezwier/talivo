import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Settings, Community and Log out above the profile cards.
class ProfileActionRow extends StatelessWidget {
  const ProfileActionRow({
    super.key,
    this.onSettings,
    this.onCommunity,
    this.onLogout,
  });

  final VoidCallback? onSettings;
  final VoidCallback? onCommunity;
  final VoidCallback? onLogout;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final color =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6);
    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w500,
        );
    Widget action(IconData icon, String label, VoidCallback? onPressed) =>
        Expanded(
          child: TextButton.icon(
            onPressed: onPressed ?? () {},
            icon: Icon(icon, size: 18, color: color),
            label: Text(label, style: textStyle),
            style: TextButton.styleFrom(
              foregroundColor: color,
              padding: const EdgeInsets.symmetric(vertical: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        );
    return Row(
      children: [
        action(Icons.settings_outlined, l10n.settingsTitle, onSettings),
        action(Icons.groups_outlined, l10n.profileCommunity, onCommunity),
        action(Icons.logout, l10n.profileLogout, onLogout),
      ],
    );
  }
}
