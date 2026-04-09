import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_tab.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Tracks nested grammar article routes so the shell can persist the open article
/// when the end drawer is torn down.
class GrammarDrawerArticleRouteObserver extends NavigatorObserver {
  GrammarDrawerArticleRouteObserver(this.onArticleCatalogId);

  final ValueChanged<int?> onArticleCatalogId;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name == 'grammar_article') {
      onArticleCatalogId(route.settings.arguments as int?);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name == 'grammar_article') {
      onArticleCatalogId(null);
    }
  }
}

/// Right-hand [Drawer] for the language-features catalog — same structure as [InfoDrawer],
/// using the framework’s drawer motion (open/close, drag, scrim).
class GrammarCatalogEndDrawer extends StatelessWidget {
  const GrammarCatalogEndDrawer({
    super.key,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.scrollController,
    required this.navigatorKey,
    required this.groupBy,
    required this.onGroupByChanged,
    required this.expandedGroupKeys,
    required this.onExpandedGroupKeysChanged,
    required this.restoreArticleCatalogId,
    required this.onOpenArticleCatalogIdChanged,
  });

  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController scrollController;
  final GlobalKey<NavigatorState> navigatorKey;
  final GrammarCatalogGroupBy groupBy;
  final ValueChanged<GrammarCatalogGroupBy> onGroupByChanged;
  final Set<String> expandedGroupKeys;
  final ValueChanged<Set<String>> onExpandedGroupKeysChanged;
  final int? restoreArticleCatalogId;
  final ValueChanged<int?> onOpenArticleCatalogIdChanged;

  @override
  Widget build(BuildContext context) {
    final drawerWidth = MediaQuery.sizeOf(context).width;

    return Drawer(
      width: drawerWidth,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.zero,
      ),
      child: GrammarCatalogPanel(
        learningLanguageCode: learningLanguageCode,
        nativeLanguageCode: nativeLanguageCode,
        scrollController: scrollController,
        navigatorKey: navigatorKey,
        groupBy: groupBy,
        onGroupByChanged: onGroupByChanged,
        expandedGroupKeys: expandedGroupKeys,
        onExpandedGroupKeysChanged: onExpandedGroupKeysChanged,
        restoreArticleCatalogId: restoreArticleCatalogId,
        onOpenArticleCatalogIdChanged: onOpenArticleCatalogIdChanged,
        onClose: () => Navigator.of(context).pop(),
      ),
    );
  }
}

/// Header + catalog body (shared chrome with [InfoDrawer]).
class GrammarCatalogPanel extends StatefulWidget {
  const GrammarCatalogPanel({
    super.key,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    required this.scrollController,
    required this.navigatorKey,
    required this.groupBy,
    required this.onGroupByChanged,
    required this.expandedGroupKeys,
    required this.onExpandedGroupKeysChanged,
    required this.restoreArticleCatalogId,
    required this.onOpenArticleCatalogIdChanged,
    required this.onClose,
  });

  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController scrollController;
  final GlobalKey<NavigatorState> navigatorKey;
  final GrammarCatalogGroupBy groupBy;
  final ValueChanged<GrammarCatalogGroupBy> onGroupByChanged;
  final Set<String> expandedGroupKeys;
  final ValueChanged<Set<String>> onExpandedGroupKeysChanged;
  final int? restoreArticleCatalogId;
  final ValueChanged<int?> onOpenArticleCatalogIdChanged;
  final VoidCallback onClose;

  @override
  State<GrammarCatalogPanel> createState() => _GrammarCatalogPanelState();
}

class _GrammarCatalogPanelState extends State<GrammarCatalogPanel> {
  late final GrammarDrawerArticleRouteObserver _articleRouteObserver;

  @override
  void initState() {
    super.initState();
    _articleRouteObserver = GrammarDrawerArticleRouteObserver(
      widget.onOpenArticleCatalogIdChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final topBarColor = Theme.of(context).colorScheme.primary;
    const topBarTextColor = Colors.white;
    final surfaceColor = Theme.of(context).colorScheme.surface;
    final l10n = AppLocalizations.of(context)!;
    final onClose = widget.onClose;

    return Material(
      color: Colors.transparent,
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top,
              left: 16.0,
              right: 16.0,
              bottom: 6.0,
            ),
            decoration: BoxDecoration(
              color: topBarColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 2,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const AppLogo(
                      assetPath: 'assets/images/app_logo_transparant.png',
                      width: 40,
                      height: 40,
                    ),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.lemmaActionGrammarLabel,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: AppTypography.scaleFontSize(24),
                            color: topBarTextColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  icon: const Icon(Icons.close, color: topBarTextColor),
                  onPressed: onClose,
                  tooltip: l10n.aboutClose,
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              color: surfaceColor,
              // Do not wrap [Navigator] in a [GestureDetector] that registers
              // horizontal-drag recognizers — it steals taps from the article back chevron.
              child: Navigator(
                key: widget.navigatorKey,
                observers: <NavigatorObserver>[_articleRouteObserver],
                initialRoute: '/',
                onGenerateInitialRoutes: (navigator, initialRoute) {
                  return [
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: '/'),
                      builder: (context) => GrammarCatalogTab(
                        learningLanguageCode: widget.learningLanguageCode,
                        nativeLanguageCode: widget.nativeLanguageCode,
                        isCurrentTab: true,
                        tutorialRunId: 0,
                        embedInSheet: true,
                        sheetScrollController: widget.scrollController,
                        inlineArticleNavigator: true,
                        grammarNavigator: navigator,
                        groupBy: widget.groupBy,
                        onGroupByChanged: widget.onGroupByChanged,
                        expandedGroupKeys: widget.expandedGroupKeys,
                        onExpandedGroupKeysChanged:
                            widget.onExpandedGroupKeysChanged,
                        restoreArticleCatalogId: widget.restoreArticleCatalogId,
                        onOpenArticleCatalogIdChanged:
                            widget.onOpenArticleCatalogIdChanged,
                      ),
                    ),
                  ];
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
