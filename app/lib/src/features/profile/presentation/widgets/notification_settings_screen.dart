import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Notification preferences: 4 toggles (card creation, cards due, daily reminder, trophies) + time picker.
/// Shown from Settings drawer and from Account settings.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});
  static const int _minuteStep = 15;

  static int minutesToHour(int minutes) => minutes ~/ 60;
  static int minutesToMinute(int minutes) => minutes % 60;
  static int timeOfDayToMinutes(TimeOfDay t) => t.hour * 60 + t.minute;
  static int _snapToStep(int minute) => (minute ~/ _minuteStep) * _minuteStep;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsNotificationsTitle),
      ),
      body: Consumer<AuthProvider>(
        builder: (context, auth, _) {
          final user = auth.currentUser;
          if (user == null) {
            return const Center(child: Text('Sign in to manage notifications'));
          }
          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            children: [
              SwitchListTile(
                title: Text(
                  l10n.settingsNotificationsCardCreation,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                ),
                value: user.pushCardCreationEnabled,
                onChanged: (value) async {
                  await auth.updatePushPreferences(pushCardCreationEnabled: value);
                },
              ),
              SwitchListTile(
                title: Text(
                  l10n.settingsNotificationsCardsDue,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                ),
                subtitle: Text(
                  l10n.settingsNotificationsCardsDueMessage,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(13)),
                ),
                value: user.pushCardsDueEnabled,
                onChanged: (value) async {
                  await auth.updatePushPreferences(pushCardsDueEnabled: value);
                },
              ),
              SwitchListTile(
                title: Text(
                  l10n.settingsNotificationsDailyReminder,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                ),
                subtitle: Text(
                  l10n.settingsNotificationsDailyReminderMessage,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(13)),
                ),
                value: user.pushDailyReminderEnabled,
                onChanged: (value) async {
                  await auth.updatePushPreferences(pushDailyReminderEnabled: value);
                },
              ),
              if (user.pushDailyReminderEnabled) ...[
                const SizedBox(height: 8),
                ListTile(
                  title: Text(
                    l10n.settingsNotificationsDailyReminderTime,
                    style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                  ),
                  trailing: Text(
                    _formatMinutes(user.dailyReminderMinutes),
                    style: TextStyle(
                      fontSize: AppTypography.scaleFontSize(16),
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  onTap: () async {
                    final initial = TimeOfDay(
                      hour: NotificationSettingsScreen.minutesToHour(user.dailyReminderMinutes),
                      minute: NotificationSettingsScreen.minutesToMinute(user.dailyReminderMinutes),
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
                        dailyReminderMinutes: NotificationSettingsScreen.timeOfDayToMinutes(snapped),
                      );
                    }
                  },
                ),
              ],
              SwitchListTile(
                title: Text(
                  l10n.settingsNotificationsTrophies,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                ),
                subtitle: Text(
                  l10n.settingsNotificationsTrophiesMessage,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(13)),
                ),
                value: user.pushTrophyEnabled,
                onChanged: (value) async {
                  await auth.updatePushPreferences(pushTrophyEnabled: value);
                },
              ),
              SwitchListTile(
                title: Text(
                  l10n.settingsNotificationsSharing,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                ),
                value: user.pushSharingEnabled,
                onChanged: (value) async {
                  await auth.updatePushPreferences(pushSharingEnabled: value);
                },
              ),
              SwitchListTile(
                title: Text(
                  l10n.settingsNotificationsFriendRequests,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                ),
                value: user.pushFriendRequestsEnabled,
                onChanged: (value) async {
                  await auth.updatePushPreferences(pushFriendRequestsEnabled: value);
                },
              ),
            ],
          );
        },
      ),
    );
  }

  static String _formatMinutes(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }
}
