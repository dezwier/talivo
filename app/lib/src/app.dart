import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/app_router.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/presentation/widgets/force_update_gate.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/force_update_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';

class TalivoApp extends StatefulWidget {
  const TalivoApp({super.key});

  @override
  State<TalivoApp> createState() => _TalivoAppState();
}

class _TalivoAppState extends State<TalivoApp> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  // Build the router once so navigation state persists across theme/locale rebuilds.
  late final GoRouter _router = createAppRouter();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        Provider.of<LanguagesProvider>(context, listen: false)
            .startForegroundPolling();
      } catch (_) {}
      try {
        unawaited(
          Provider.of<ForceUpdateProvider>(context, listen: false).refresh(),
        );
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          final languagesProvider =
              Provider.of<LanguagesProvider>(context, listen: false);
          languagesProvider.startForegroundPolling();
          unawaited(languagesProvider.refresh(force: true));
        } catch (error, stackTrace) {
          debugPrint(
            'Failed to refresh languages on resume: $error\n$stackTrace',
          );
        }
        try {
          unawaited(
            Provider.of<ForceUpdateProvider>(context, listen: false).refresh(),
          );
        } catch (error, stackTrace) {
          debugPrint(
            'Failed to refresh force-update check on resume: $error\n$stackTrace',
          );
        }
        try {
          final auth = Provider.of<AuthProvider>(context, listen: false);
          if (auth.isLoggedIn) {
            final uid = auth.currentUser?.id;
            final store =
                Provider.of<UserNotificationStore>(context, listen: false);
            if (uid != null) {
              store.refreshInBackground(authenticatedUserId: uid);
            }
          }
        } catch (error, stackTrace) {
          debugPrint(
            'Failed to refresh notification store on resume: $error\n$stackTrace',
          );
        }
      });
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      try {
        Provider.of<LanguagesProvider>(context, listen: false)
            .stopForegroundPolling();
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<AppLocaleProvider, ThemeModeProvider>(
      builder: (context, appLocaleProvider, themeModeProvider, _) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final screenWidth = constraints.maxWidth;
            final fontScale = AppTypography.getFontScale(screenWidth);
            final locale = appLocaleProvider.locale ?? defaultAppLocale;

            return MaterialApp.router(
              scaffoldMessengerKey: _scaffoldMessengerKey,
              title: 'Talivo',
              debugShowCheckedModeBanner: false,
              locale: locale,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              routerConfig: _router,
              builder: (context, child) {
                final mediaQuery = MediaQuery.of(context);
                // Do not replace the platform TextScaler with TextScaler.linear:
                // iOS Dynamic Type uses a nonlinear SystemTextScaler; using
                // scale(1.0) as a single factor breaks real font sizes.
                final textScaler = AppTypography.relativeFontScaleFactor == 1.0
                    ? mediaQuery.textScaler
                    : _AppRelativeTextScaler(
                        mediaQuery.textScaler,
                        AppTypography.relativeFontScaleFactor,
                      );
                return MediaQuery(
                  data: mediaQuery.copyWith(textScaler: textScaler),
                  child: ForceUpdateGate(
                    child: child ?? const SizedBox.shrink(),
                  ),
                );
              },
              theme: ThemeData(
                colorScheme: AppColors.lightColorScheme,
                scaffoldBackgroundColor: AppColors.lightBackground,
                useMaterial3: true,
                textTheme: AppTypography.getScaledTextTheme(
                  ThemeData.light(useMaterial3: true).textTheme,
                  scale: fontScale,
                ),
                navigationBarTheme: const NavigationBarThemeData(
                  indicatorColor: AppColors.lightNavBarIndicator,
                ),
              ),
              darkTheme: ThemeData(
                colorScheme: AppColors.darkColorScheme,
                scaffoldBackgroundColor: AppColors.darkBackground,
                useMaterial3: true,
                textTheme: AppTypography.getScaledTextTheme(
                  ThemeData.dark(useMaterial3: true).textTheme,
                  scale: fontScale,
                ),
                navigationBarTheme: const NavigationBarThemeData(
                  indicatorColor: AppColors.darkNavBarIndicator,
                ),
              ),
              themeMode: themeModeProvider.themeMode,
            );
          },
        );
      },
    );
  }
}

/// Applies [relative] on top of [parent] so iOS/Android accessibility text
/// curves stay intact (unlike collapsing to [TextScaler.linear]).
final class _AppRelativeTextScaler extends TextScaler {
  const _AppRelativeTextScaler(this._parent, this._relative);

  final TextScaler _parent;
  final double _relative;

  @override
  double scale(double fontSize) => _parent.scale(fontSize) * _relative;

  @override
  double get textScaleFactor {
    // Required by [TextScaler]; parent uses the same deprecated estimate as the SDK.
    // ignore: deprecated_member_use
    return _parent.textScaleFactor * _relative;
  }

  @override
  bool operator ==(Object other) {
    return other is _AppRelativeTextScaler &&
        other._relative == _relative &&
        other._parent == _parent;
  }

  @override
  int get hashCode => Object.hash(_parent, _relative);

  @override
  String toString() => 'AppRelativeTextScaler($_relative * $_parent)';
}
