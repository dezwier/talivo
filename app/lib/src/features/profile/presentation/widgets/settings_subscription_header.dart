import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Talivo's subscription (Free or Premium) at the top of the shared Account
/// tab; the rest of that tab is `AccountTab` from lfd_account.
class SettingsSubscriptionHeader extends StatelessWidget {
  const SettingsSubscriptionHeader({
    super.key,
    required this.currentUser,
    this.onOpenPremiumDrawer,
  });

  /// The user when the sheet opened; the live one comes from [AuthProvider].
  final User currentUser;

  /// When set, tapping the Premium chip opens the premium comparison drawer.
  /// Called with [showCta: false] when the user is already premium.
  final void Function({bool showCta})? onOpenPremiumDrawer;

  @override
  Widget build(BuildContext context) {
    final liveUser = context.watch<AuthProvider>().currentUser ?? currentUser;
    final isFree = !liveUser.isSubscriber;
    final l10n = AppLocalizations.of(context)!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(
          l10n.profileSubscriptionStatus,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (isFree) ...[
              Expanded(
                child: _SubscriptionChip(
                  label: l10n.profileFree,
                  isSelected: true,
                  icon: Icons.person_outline,
                  onTap: null,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: _SubscriptionChip(
                label: l10n.profilePremium,
                isSelected: !isFree,
                icon: Icons.workspace_premium,
                onTap: onOpenPremiumDrawer != null ? () => onOpenPremiumDrawer!(showCta: isFree) : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SubscriptionChip extends StatelessWidget {
  const _SubscriptionChip({
    required this.label,
    required this.isSelected,
    required this.icon,
    this.onTap,
  });

  final String label;
  final bool isSelected;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    final surface = Theme.of(context).colorScheme.surface;
    final outline = Theme.of(context).colorScheme.outline;

    // For free users, the Premium chip is tappable: use same style as membership drawer button (black on light theme).
    final isFilledStyle = !isSelected && onTap != null;

    final child = Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: isFilledStyle ? primary : (isSelected ? primary.withValues(alpha: 0.12) : surface),
        borderRadius: BorderRadius.circular(12),
        border: isFilledStyle
            ? null
            : Border.all(
                color: isSelected ? primary : outline.withValues(alpha: 0.3),
                width: isSelected ? 1.5 : 1,
              ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 20,
            color: isFilledStyle ? onPrimary : (isSelected ? primary : outline),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: isSelected || isFilledStyle ? FontWeight.w600 : FontWeight.w500,
              color: isFilledStyle ? onPrimary : (isSelected ? primary : outline),
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: child,
        ),
      );
    }
    return child;
  }
}
