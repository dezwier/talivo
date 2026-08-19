import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_section.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shell for the bottom-nav "Guide" tab: language-feature articles (sounds,
/// writing, grammar, meaning, usage), not just grammar.
class GuideScreen extends StatelessWidget {
  const GuideScreen({
    super.key,
    this.isCurrentTab = true,
  });

  /// When false, catalog loading is deferred until the tab is first shown.
  final bool isCurrentTab;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.watch<AuthProvider>().currentUser;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(
          title: l10n.navGuide,
          description: l10n.guideScreenDescription,
          icon: Icons.menu_book_rounded,
        ),
        Expanded(
          child: LearnMicroArticlesSection(
            learningLanguageCode: user?.langLearning,
            nativeLanguageCode: user?.langNative,
            isOnline: isOnline,
            isCurrentTab: isCurrentTab,
          ),
        ),
      ],
    );
  }
}
