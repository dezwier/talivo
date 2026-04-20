import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/providers/app_locale_provider.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/app_router.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';

class TalivoApp extends StatefulWidget {
  const TalivoApp({super.key});

  @override
  State<TalivoApp> createState() => _TalivoAppState();
}

class _TalivoAppState extends State<TalivoApp> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          final auth = Provider.of<AuthProvider>(context, listen: false);
          if (auth.isLoggedIn) {
            Provider.of<UserNotificationStore>(context, listen: false)
                .refresh();
          }
        } catch (error, stackTrace) {
          debugPrint(
            'Failed to refresh notification store on resume: $error\n$stackTrace',
          );
        }
      });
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
              routerConfig: createAppRouter(),
              builder: (context, child) {
                final mediaQuery = MediaQuery.of(context);
                final deviceScale = mediaQuery.textScaler.scale(1.0);
                final effectiveScale =
                    deviceScale * AppTypography.relativeFontScaleFactor;
                return MediaQuery(
                  data: mediaQuery.copyWith(
                    textScaler: TextScaler.linear(effectiveScale),
                  ),
                  child: child!,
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
