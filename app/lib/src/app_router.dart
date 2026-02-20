import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:archipelago/src/app.dart';
import 'package:archipelago/src/features/legal/presentation/privacy_policy_screen.dart';

/// Root navigator key for [GoRouter]. Used so the app can show a single route tree.
final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// App router: `/` = main app, `/privacy` = privacy policy (for web URL and in-app link).
GoRouter createAppRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) => const TalivoAppHome(),
      ),
      GoRoute(
        path: '/privacy',
        builder: (BuildContext context, GoRouterState state) => const PrivacyPolicyScreen(),
      ),
    ],
  );
}
