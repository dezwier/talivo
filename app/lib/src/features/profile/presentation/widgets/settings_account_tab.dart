import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

String _formatResetsAt(String isoDate) {
  try {
    final dt = DateTime.parse(isoDate);
    return DateFormat.MMMd().format(dt);
  } catch (_) {
    return isoDate;
  }
}

/// Account tab: subscription, quota, email/password, sign-in methods, delete actions.
class SettingsAccountTab extends StatelessWidget {
  const SettingsAccountTab({
    super.key,
    required this.currentUser,
    required this.scrollController,
    required this.quotaLoading,
    required this.dailyLimit,
    required this.remainingToday,
    required this.exportQuotaLoading,
    required this.exportLimit,
    required this.exportRemainingThisWeek,
    required this.exportResetsAt,
    required this.emailController,
    required this.currentPasswordController,
    required this.newPasswordController,
    required this.confirmPasswordController,
    required this.emailValidator,
    required this.newPasswordValidator,
    required this.confirmPasswordValidator,
    required this.linkedAccountRows,
    required this.isLoadingLinked,
    required this.onRequestDeleteAllData,
    required this.onRequestDeleteAccount,
    this.onOpenPremiumDrawer,
  });

  /// When set, tapping the Premium chip opens the premium comparison drawer.
  /// Call with [showCta: false] when user is already premium (drawer without CTA button).
  final void Function({bool showCta})? onOpenPremiumDrawer;

  final User currentUser;
  final ScrollController? scrollController;
  final bool quotaLoading;
  final int? dailyLimit;
  final int? remainingToday;
  final bool exportQuotaLoading;
  final int? exportLimit;
  final int? exportRemainingThisWeek;
  final String? exportResetsAt;
  final TextEditingController emailController;
  final TextEditingController currentPasswordController;
  final TextEditingController newPasswordController;
  final TextEditingController confirmPasswordController;
  final String? Function(String?) emailValidator;
  final String? Function(String?) newPasswordValidator;
  final String? Function(String?) confirmPasswordValidator;
  final List<Widget> linkedAccountRows;
  final bool isLoadingLinked;
  final VoidCallback onRequestDeleteAllData;
  final VoidCallback onRequestDeleteAccount;

  @override
  Widget build(BuildContext context) {
    final isFree = !currentUser.isSubscriber;
    final l10n = AppLocalizations.of(context)!;

    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 24),
          Text(
            l10n.profileSubscriptionStatus,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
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
                  isSelected: isFree ? false : true,
                  icon: Icons.workspace_premium,
                  onTap: onOpenPremiumDrawer != null
                      ? () => onOpenPremiumDrawer!(showCta: isFree)
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (quotaLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            Text(
              remainingToday != null && dailyLimit != null
                  ? l10n.profileCardsTodayQuota(remainingToday.toString(), dailyLimit.toString())
                  : l10n.profileCardsPerDayLimit((currentUser.isSubscriber ? 20 : 5).toString()),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
          const SizedBox(height: 8),
          if (exportQuotaLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (currentUser.isSubscriber)
            Text(
              l10n.profileExportQuotaUnlimited,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            )
          else if (exportRemainingThisWeek != null && exportLimit != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.profileExportsThisWeekQuota(
                    exportRemainingThisWeek.toString(),
                    exportLimit.toString(),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
                if (exportResetsAt != null && exportResetsAt!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    l10n.profileExportQuotaResetsOn(_formatResetsAt(exportResetsAt!)),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ],
            )
          else
            Text(
              l10n.profileExportsPerWeekLimit('1'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
          const SizedBox(height: 22),
          Text(
            l10n.profileEmailAndPassword,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: emailController,
            decoration: InputDecoration(
              labelText: l10n.authEmailLabel,
              border: const OutlineInputBorder(),
            ),
            keyboardType: TextInputType.emailAddress,
            validator: emailValidator,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: currentPasswordController,
            decoration: InputDecoration(
              labelText: l10n.profileCurrentPassword,
              border: const OutlineInputBorder(),
            ),
            obscureText: true,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: newPasswordController,
            decoration: InputDecoration(
              labelText: l10n.profileNewPassword,
              border: const OutlineInputBorder(),
            ),
            obscureText: true,
            validator: newPasswordValidator,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: confirmPasswordController,
            decoration: InputDecoration(
              labelText: l10n.profileConfirmNewPassword,
              border: const OutlineInputBorder(),
            ),
            obscureText: true,
            validator: confirmPasswordValidator,
          ),
          const SizedBox(height: 24),
          Text(
            l10n.profileSignInMethods,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          if (isLoadingLinked)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            ...linkedAccountRows,
          const SizedBox(height: 32),
          Text(
            'Delete',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRequestDeleteAllData,
                  icon: Icon(Icons.delete_sweep, color: Theme.of(context).colorScheme.error),
                  label: Text('Delete data', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Theme.of(context).colorScheme.error),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRequestDeleteAccount,
                  icon: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
                  label: Text('Delete account', style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Theme.of(context).colorScheme.error),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 24),
        ],
      ),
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
