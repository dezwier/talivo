import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:archipelago/src/app_home.dart';
import 'package:archipelago/src/common_widgets/language_change_coordinator.dart';

/// Root navigator key for [GoRouter]. Used so the app can show a single route tree.
final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// App router: `/` = main app. Legal pages live on learnfromdata.ai/talivo (shared lfd_legal).
GoRouter createAppRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    // The iPhone glass bar steps aside for sheets and dialogs (cupertino_native_better).
    observers: [CNTabBarRouteObserver()],
    initialLocation: '/',
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) =>
            const LanguageChangeCoordinator(child: TalivoAppHome()),
      ),
    ],
  );
}
