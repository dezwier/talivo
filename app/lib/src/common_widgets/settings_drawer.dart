import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/constants/app_version.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/constants/app_typography.dart';

class SettingsDrawer extends StatefulWidget {
  final bool isLoggedIn;
  final ThemeMode themeMode;
  final void Function(ThemeMode) onThemeModeChanged;

  const SettingsDrawer({
    super.key,
    required this.isLoggedIn,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  @override
  State<SettingsDrawer> createState() => _SettingsDrawerState();
}

class _SettingsDrawerState extends State<SettingsDrawer> {
  static const int _minuteStep = 15;
  static String _formatDailyReminderMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
  static int _snapToStep(int minute) => (minute ~/ _minuteStep) * _minuteStep;

  Future<void> _handleLogout(AuthProvider authProvider) async {
    // Clear user notifications; switch task notifications to no user (so they reappear for that user on next login)
    if (mounted) {
      try {
        Provider.of<UserNotificationStore>(context, listen: false).clear();
      } catch (_) {}
    }
    // Close drawer first to avoid context issues
    if (mounted) {
      try {
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop(); // Close the drawer
        }
      } catch (e) {
        // Ignore if Navigator is not available
      }
    }
    
    // Then perform logout async operation
    await authProvider.logout();
  }

  @override
  Widget build(BuildContext context) {
    // Use theme colors for consistency
    final topBarColor = Theme.of(context).colorScheme.primary;
    const topBarTextColor = Colors.white;
    final surfaceColor = Theme.of(context).colorScheme.surface;
    
    final authProvider = Provider.of<AuthProvider>(context, listen: false);

    // Responsive drawer width: smaller on big screens, same on mobile
    final screenWidth = MediaQuery.of(context).size.width;
    final drawerWidth = kIsWeb && screenWidth > 600
        ? 350.0 // Fixed width on big screens
        : screenWidth * 0.7; // Percentage on mobile

    return Drawer(
      key: ValueKey('drawer_${widget.isLoggedIn}'),
      width: drawerWidth,
      backgroundColor: Colors.transparent,
      child: Column(
        children: [
          // Top section - uses theme primary color
          Container(
            height: kToolbarHeight + MediaQuery.of(context).padding.top,
            decoration: BoxDecoration(
              color: topBarColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 2,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top,
                left: 16.0,
                right: 16.0,
                bottom: 8.0,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.settingsTitle,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: AppTypography.scaleFontSize(24),
                          color: topBarTextColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Middle section - light
          Expanded(
            child: Container(
              color: surfaceColor,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  const SizedBox(height: 22),
                  // Notification toggles inline - only when logged in
                  if (widget.isLoggedIn)
                    Consumer<AuthProvider>(
                      builder: (context, auth, _) {
                        final user = auth.currentUser;
                        if (user == null) return const SizedBox.shrink();
                        final l10n = AppLocalizations.of(context)!;
                        final theme = Theme.of(context);
                        final smallLabelStyle = theme.textTheme.bodySmall;
                        const checkboxDensity = VisualDensity.compact;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                              child: Text(
                                l10n.settingsNotificationsTitle,
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Part 1: Card creation
                                  InkWell(
                                    onTap: () async {
                                      await auth.updatePushPreferences(
                                        pushCardCreationEnabled: !user.pushCardCreationEnabled,
                                      );
                                    },
                                    child: Row(
                                      children: [
                                        Checkbox(
                                          value: user.pushCardCreationEnabled,
                                          visualDensity: checkboxDensity,
                                          materialTapTargetSize: MaterialTapTargetSize.padded,
                                          onChanged: (value) async {
                                            if (value != null) await auth.updatePushPreferences(pushCardCreationEnabled: value);
                                          },
                                        ),
                                        Flexible(
                                          child: Text(
                                            l10n.settingsNotificationsCardCreation,
                                            style: smallLabelStyle,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.left,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  // Part 2: Cards due
                                  InkWell(
                                    onTap: () async {
                                      await auth.updatePushPreferences(
                                        pushCardsDueEnabled: !user.pushCardsDueEnabled,
                                      );
                                    },
                                    child: Row(
                                      children: [
                                        Checkbox(
                                          value: user.pushCardsDueEnabled,
                                          visualDensity: checkboxDensity,
                                          materialTapTargetSize: MaterialTapTargetSize.padded,
                                          onChanged: (value) async {
                                            if (value != null) await auth.updatePushPreferences(pushCardsDueEnabled: value);
                                          },
                                        ),
                                        Flexible(
                                          child: Text(
                                            l10n.settingsNotificationsCardsDue,
                                            style: smallLabelStyle,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.left,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  // Part 3: Daily reminder with time inline (when visible)
                                  InkWell(
                                    onTap: () async {
                                      await auth.updatePushPreferences(
                                        pushDailyReminderEnabled: !user.pushDailyReminderEnabled,
                                      );
                                    },
                                    child: Row(
                                      children: [
                                        Checkbox(
                                          value: user.pushDailyReminderEnabled,
                                          visualDensity: checkboxDensity,
                                          materialTapTargetSize: MaterialTapTargetSize.padded,
                                          onChanged: (value) async {
                                            if (value != null) await auth.updatePushPreferences(pushDailyReminderEnabled: value);
                                          },
                                        ),
                                        Flexible(
                                          child: Text(
                                            l10n.settingsNotificationsDailyReminder,
                                            style: smallLabelStyle,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.left,
                                          ),
                                        ),
                                        if (user.pushDailyReminderEnabled) ...[
                                          const SizedBox(width: 8),
                                          InkWell(
                                            onTap: () async {
                                              final initial = TimeOfDay(
                                                hour: user.dailyReminderMinutes ~/ 60,
                                                minute: user.dailyReminderMinutes % 60,
                                              );
                                              final picked = await showTimePicker(
                                                context: context,
                                                initialTime: initial,
                                              );
                                              if (picked != null && context.mounted) {
                                                final snapped = TimeOfDay(
                                                  hour: picked.hour,
                                                  minute: _snapToStep(picked.minute),
                                                );
                                                await auth.updatePushPreferences(
                                                  dailyReminderMinutes:
                                                      snapped.hour * 60 + snapped.minute,
                                                );
                                              }
                                            },
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.schedule, size: 18, color: theme.colorScheme.primary),
                                                const SizedBox(width: 4),
                                                Text(
                                                  _formatDailyReminderMinutes(user.dailyReminderMinutes),
                                                  style: smallLabelStyle?.copyWith(color: theme.colorScheme.primary),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  // Part 4: Trophies and awards
                                  InkWell(
                                    onTap: () async {
                                      await auth.updatePushPreferences(
                                        pushTrophyEnabled: !user.pushTrophyEnabled,
                                      );
                                    },
                                    child: Row(
                                      children: [
                                        Checkbox(
                                          value: user.pushTrophyEnabled,
                                          visualDensity: checkboxDensity,
                                          materialTapTargetSize: MaterialTapTargetSize.padded,
                                          onChanged: (value) async {
                                            if (value != null) await auth.updatePushPreferences(pushTrophyEnabled: value);
                                          },
                                        ),
                                        Flexible(
                                          child: Text(
                                            l10n.settingsNotificationsTrophies,
                                            style: smallLabelStyle,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.left,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  InkWell(
                                    onTap: () async {
                                      await auth.updatePushPreferences(
                                        pushSharingEnabled: !user.pushSharingEnabled,
                                      );
                                    },
                                    child: Row(
                                      children: [
                                        Checkbox(
                                          value: user.pushSharingEnabled,
                                          visualDensity: checkboxDensity,
                                          materialTapTargetSize: MaterialTapTargetSize.padded,
                                          onChanged: (value) async {
                                            if (value != null) {
                                              await auth.updatePushPreferences(pushSharingEnabled: value);
                                            }
                                          },
                                        ),
                                        Flexible(
                                          child: Text(
                                            l10n.settingsNotificationsSharing,
                                            style: smallLabelStyle,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.left,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  InkWell(
                                    onTap: () async {
                                      await auth.updatePushPreferences(
                                        pushFriendRequestsEnabled: !user.pushFriendRequestsEnabled,
                                      );
                                    },
                                    child: Row(
                                      children: [
                                        Checkbox(
                                          value: user.pushFriendRequestsEnabled,
                                          visualDensity: checkboxDensity,
                                          materialTapTargetSize: MaterialTapTargetSize.padded,
                                          onChanged: (value) async {
                                            if (value != null) {
                                              await auth.updatePushPreferences(pushFriendRequestsEnabled: value);
                                            }
                                          },
                                        ),
                                        Flexible(
                                          child: Text(
                                            l10n.settingsNotificationsFriendRequests,
                                            style: smallLabelStyle,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.left,
                                          ),
                                        ),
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
                  // Logout button - only show when logged in
                  if (widget.isLoggedIn)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Row(
                        children: [
                          const SizedBox(width: 8),
                          Text(
                            AppLocalizations.of(context)!.profileLogout,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: Icon(
                              Icons.logout,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            onPressed: () {
                              _handleLogout(authProvider);
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Bottom section - matches scaffold background with separator line
          Container(
            color: surfaceColor,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Thin separation line
                Divider(
                  height: 1,
                  thickness: 1,
                  color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.aboutVersionLabel(appVersion),
                        style: TextStyle(
                          fontSize: AppTypography.scaleFontSize(10),
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

