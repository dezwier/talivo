import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_section.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Catalog of language-feature articles (sounds, writing, grammar, meaning,
/// usage). Opened from Course via [openAsRoute]; not level-locked.
class GuideScreen extends StatelessWidget {
  const GuideScreen({
    super.key,
    this.isCurrentTab = true,
    this.asRoute = false,
  });

  /// When false, catalog loading is deferred until the tab is first shown.
  final bool isCurrentTab;

  final bool asRoute;

  static Future<void> openAsRoute(BuildContext context) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const GuideScreen(asRoute: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.watch<AuthProvider>().currentUser;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!asRoute)
          ScreenHeader(
            title: l10n.navGuide,
            description: l10n.guideScreenDescription,
            icon: Icons.menu_book_rounded,
          ),
        Expanded(
          child: LearnMicroArticlesSection(
            key: ValueKey<String>(
              'guide-catalog-${user?.id}-${user?.langLearning}-${user?.langNative}',
            ),
            learningLanguageCode: user?.langLearning,
            nativeLanguageCode: user?.langNative,
            userId: user?.id,
            isOnline: isOnline,
            isCurrentTab: isCurrentTab,
          ),
        ),
      ],
    );
    if (!asRoute) return body;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navGuide),
      ),
      body: SafeArea(child: body),
    );
  }
}
