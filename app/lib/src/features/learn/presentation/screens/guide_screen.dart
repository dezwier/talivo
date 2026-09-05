import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_group_by.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_section.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Catalog of language-feature articles (sounds, writing, grammar, meaning,
/// usage). Opened from Course via [openAsRoute]; not level-locked.
class GuideScreen extends StatefulWidget {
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
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (ctx, _, __) {
          return overlayDismissScope(
            enabled: true,
            onDismiss: () => Navigator.of(ctx).pop(),
            child: const GuideScreen(asRoute: true),
          );
        },
      ),
    );
  }

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  GrammarCatalogGroupBy _groupBy = GrammarCatalogGroupBy.cefr;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final user = context.watch<AuthProvider>().currentUser;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final body = LearnMicroArticlesSection(
      learningLanguageCode: user?.langLearning,
      nativeLanguageCode: user?.langNative,
      isOnline: isOnline,
      isCurrentTab: widget.isCurrentTab,
      groupBy: _groupBy,
    );
    if (!widget.asRoute) return body;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(l10n.guideCatalogSectionTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GrammarCatalogGroupByToggle(
              groupBy: _groupBy,
              onChanged: (next) => setState(() => _groupBy = next),
            ),
          ),
        ],
      ),
      body: SafeArea(child: body),
    );
  }
}
