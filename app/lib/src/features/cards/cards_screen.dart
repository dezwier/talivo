import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/dictionary_screen.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topics_tab_content.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Bottom-nav destination combining dictionary cards and topic islands with inner tabs.
class CardsScreen extends StatefulWidget {
  /// When false, child screens defer heavy loads until this tab is selected.
  final bool isCurrentTab;
  final void Function()? onNavigateToProfile;

  const CardsScreen({
    super.key,
    this.isCurrentTab = true,
    this.onNavigateToProfile,
  });

  @override
  State<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final GlobalKey<DictionaryScreenState> _dictionaryKey =
      GlobalKey<DictionaryScreenState>();
  final GlobalKey<TopicsTabContentState> _topicsKey =
      GlobalKey<TopicsTabContentState>();
  final ValueNotifier<int?> _filteredCardCount = ValueNotifier<int?>(null);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _filteredCardCount.dispose();
    super.dispose();
  }

  void _onInfoPressed() {
    if (_tabController.index == 0) {
      _dictionaryKey.currentState?.startDictionaryTutorial();
    } else {
      _topicsKey.currentState?.startTopicsTutorial();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final outer = widget.isCurrentTab;
    final tabIndex = _tabController.index;

    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(
          title: l10n.navCards,
          description: l10n.cardsScreenDescription,
          icon: Icons.view_carousel_rounded,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: colorScheme.surface,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TabBar(
                        controller: _tabController,
                        dividerColor: Colors.transparent,
                        dividerHeight: 0,
                        tabs: [
                          Tab(
                            child: ValueListenableBuilder<int?>(
                              valueListenable: _filteredCardCount,
                              builder: (context, count, _) {
                                final subtleStyle =
                                    theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.52),
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                );
                                final titleStyle =
                                    theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                );
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      l10n.navCards,
                                      style: titleStyle,
                                    ),
                                    if (count != null) ...[
                                      Text(' (', style: subtleStyle),
                                      Text('$count', style: subtleStyle),
                                      Text(')', style: subtleStyle),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ),
                          Tab(text: l10n.navTopicIslands),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.info_outline,
                        size: 20,
                        color: colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                      onPressed: _onInfoPressed,
                      style: IconButton.styleFrom(
                        padding: const EdgeInsets.all(4),
                        minimumSize: const Size(32, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      tooltip: tabIndex == 0
                          ? l10n.dictionaryHowToUseDictionary
                          : l10n.topicsHowToUseTopics,
                    ),
                  ],
                ),
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: colorScheme.outlineVariant,
            ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _KeepAliveTab(
                child: DictionaryScreen(
                  key: _dictionaryKey,
                  isCurrentTab: outer && tabIndex == 0,
                  compactHubLayout: true,
                  filteredCardCountNotifier: _filteredCardCount,
                  onNavigateToProfile: widget.onNavigateToProfile,
                ),
              ),
              _KeepAliveTab(
                child: TopicsTabContent(
                  key: _topicsKey,
                  isCurrentTab: outer && tabIndex == 1,
                  showSectionInfoButtons: false,
                  onNavigateToProfile: widget.onNavigateToProfile,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Keeps tab content state when switching away so [TabBarView] does not dispose
/// and re-run initial loads every time the user returns to a sub-tab.
class _KeepAliveTab extends StatefulWidget {
  const _KeepAliveTab({required this.child});

  final Widget child;

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
