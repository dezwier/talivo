import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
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

  Future<void> _handleLogout(AuthProvider authProvider) async {
    // Clear user notifications; switch task notifications to no user (so they reappear for that user on next login)
    if (mounted) {
      try {
        Provider.of<UserNotificationStore>(context, listen: false).clear();
        Provider.of<TaskNotificationStore>(context, listen: false).setUserId(null);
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
                        AppLocalizations.of(context)!.aboutVersionLabel('1.0.0'),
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

