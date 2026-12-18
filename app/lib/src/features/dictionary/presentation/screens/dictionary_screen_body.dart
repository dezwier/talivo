import 'package:lfd_ui/lfd_ui.dart' show AboveTurningCards;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/presentation/cards_list_settled.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_helper.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_fab_buttons.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/views/dictionary_empty_view.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/views/dictionary_empty_search_view.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_logged_out_dummy.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_loading_placeholder.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';

/// Body of the dictionary screen: Scaffold with RefreshIndicator, CustomScrollView (header, title row, list, empty, loading more), and FAB.
class DictionaryScreenBody extends StatelessWidget {
  final ScrollController scrollController;
  final GlobalKey<ScaffoldState> scaffoldKey;
  final DictionaryController controller;
  final LanguageVisibilityHelper languageVisibilityManager;
  final bool isLoadingExport;
  final GlobalKey filterButtonKey;
  final GlobalKey tutorialFirstCardKey;
  final GlobalKey tutorialConceptInfoKey;
  final GlobalKey tutorialLemmasKey;
  final GlobalKey tutorialExportKey;
  final GlobalKey flashcardStackModeButtonKey;
  final GlobalKey createButtonKey;
  final String phraseCountText;
  final bool isLoggedIn;
  final RefreshCallback onRefresh;
  final VoidCallback? onFilterPressed;
  final VoidCallback? onExportPressed;
  final VoidCallback onStartTutorial;
  final VoidCallback? onNavigateToProfile;
  final Widget Function(PairedDictionaryItem item, bool isFirstCard)
      itemBuilder;
  final bool showLanguageSwitchIndicator;
  final List<PairedDictionaryItem>? displayItemsOverride;

  /// When true (Cards hub), omits [ScreenHeader] and title/counter/info row; parent supplies chrome.
  final bool compactHubLayout;

  final Widget? hubHeader;
  final bool deferConceptLoadUntilVisible;
  final bool conceptsLoadStarted;
  final bool conceptsLoadCompleted;

  /// Opacity used to fade FABs while list is scrolling.
  /// A listenable so FAB fades do not rebuild the card slivers.
  final ValueListenable<double> fabOpacityListenable;

  /// Notifies parent when user starts/stops scrolling.
  final ValueChanged<bool>? onScrollActivityChanged;

  /// Cards hub: learning vs testing flashcard stack toggle.
  final bool flashcardsTestingMode;
  final VoidCallback? onFlashcardStackModePressed;
  final VoidCallback? onCreatePressed;

  const DictionaryScreenBody({
    super.key,
    required this.scrollController,
    required this.scaffoldKey,
    required this.controller,
    required this.languageVisibilityManager,
    required this.isLoadingExport,
    required this.filterButtonKey,
    required this.tutorialFirstCardKey,
    required this.tutorialConceptInfoKey,
    required this.tutorialLemmasKey,
    required this.tutorialExportKey,
    required this.flashcardStackModeButtonKey,
    required this.createButtonKey,
    required this.phraseCountText,
    required this.isLoggedIn,
    required this.onRefresh,
    this.onFilterPressed,
    this.onExportPressed,
    required this.onStartTutorial,
    this.onNavigateToProfile,
    required this.itemBuilder,
    required this.showLanguageSwitchIndicator,
    this.displayItemsOverride,
    this.compactHubLayout = false,
    this.hubHeader,
    this.deferConceptLoadUntilVisible = false,
    this.conceptsLoadStarted = true,
    this.conceptsLoadCompleted = true,
    required this.fabOpacityListenable,
    this.onScrollActivityChanged,
    this.flashcardsTestingMode = false,
    this.onFlashcardStackModePressed,
    this.onCreatePressed,
  });

  List<PairedDictionaryItem> _displayItems(DictionaryController controller) {
    if (displayItemsOverride != null) return displayItemsOverride!;
    if (isLoggedIn) return controller.filteredItems;
    return [dictionaryLoggedOutDummyItem];
  }

  Widget _cardListSliver(Widget sliver, {required bool hasItems}) {
    if (!compactHubLayout || !hasItems) return sliver;
    return SliverPadding(
      padding: kDictionaryHubCardListTopPadding,
      sliver: sliver,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final waitingForCards = deferConceptLoadUntilVisible &&
        (!conceptsLoadStarted || (isLoggedIn && !conceptsLoadCompleted));
    final hasItems = _displayItems(controller).isNotEmpty;
    // Card-shaped pulses until the first page is in, never "No cards yet".
    final showCardPlaceholders = showCardsLoadingPlaceholders(
      isLoggedIn: isLoggedIn,
      deferLoad: deferConceptLoadUntilVisible,
      loadStarted: conceptsLoadStarted,
      loadCompleted: conceptsLoadCompleted,
      isLoading: controller.isLoading,
      languageSwitching: showLanguageSwitchIndicator,
      hasItems: hasItems,
    );
    CardsListSettled.value = cardsListSettledFor(
      isLoggedIn: isLoggedIn,
      loadCompleted: conceptsLoadCompleted,
      isLoading: controller.isLoading,
      languageSwitching: showLanguageSwitchIndicator,
    );
    final isWideScreen = MediaQuery.sizeOf(context).width >= 1024;
    final showPublicIslandsTail = compactHubLayout &&
        isLoggedIn &&
        !waitingForCards &&
        !showCardPlaceholders &&
        hasItems &&
        !controller.hasNextPage &&
        !controller.isLoadingMore;

    return Scaffold(
      key: scaffoldKey,
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Stack(
          children: [
            AppRefreshIndicator(
              onRefresh: onRefresh,
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (onScrollActivityChanged == null) return false;
                  if (notification is ScrollStartNotification) {
                    onScrollActivityChanged!(true);
                  } else if (notification is ScrollEndNotification) {
                    onScrollActivityChanged!(false);
                  } else if (notification is UserScrollNotification &&
                      notification.direction == ScrollDirection.idle) {
                    onScrollActivityChanged!(false);
                  }
                  return false;
                },
                child: CustomScrollView(
                  controller: scrollController,
                  cacheExtent: 250,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (!compactHubLayout) ...[
                      SliverToBoxAdapter(
                        child: ScreenHeader(
                          title: AppLocalizations.of(context)!.navDictionary,
                          description: AppLocalizations.of(context)!
                              .dictionaryScreenDescription,
                          icon: Icons.book_rounded,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding:
                              const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 4.0),
                          child: Row(
                            children: [
                              Icon(
                                Icons.book_rounded,
                                size: 20,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                AppLocalizations.of(context)!.navDictionary,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              if (phraseCountText.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Text(
                                  phraseCountText,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.6),
                                      ),
                                ),
                              ],
                              const Spacer(),
                              TipsBadgeButton(
                                onPressed: onStartTutorial,
                                tooltip: AppLocalizations.of(context)!
                                    .dictionaryHowToUseDictionary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (hubHeader != null) SliverToBoxAdapter(child: hubHeader),
                    if (showCardPlaceholders)
                      DictionaryCardsLoadingSliver(
                        topPadding: compactHubLayout
                            ? kDictionaryHubCardListTopPadding
                            : EdgeInsets.zero,
                        wide: isWideScreen,
                      )
                    else if (hasItems)
                      DictionaryCardsFadeIn(
                        key: const ValueKey<String>('dictionary-card-list'),
                        sliver: SliverLayoutBuilder(
                          builder: (context, constraints) {
                            final items = _displayItems(controller);
                            if (isWideScreen) {
                              final itemCount = items.length;
                              const cols = kDictionaryWideCardColumns;
                              final rowCount = (itemCount + cols - 1) ~/ cols;
                              return _cardListSliver(
                                SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final base = index * cols;
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 16.0, vertical: 0),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            for (var i = 0; i < cols; i++) ...[
                                              if (i > 0)
                                                const SizedBox(width: 12),
                                              Expanded(
                                                child: base + i < itemCount
                                                    ? itemBuilder(
                                                        items[base + i],
                                                        base == 0 && i == 0,
                                                      )
                                                    : const SizedBox.shrink(),
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    },
                                    childCount: rowCount,
                                    addAutomaticKeepAlives: false,
                                  ),
                                ),
                                hasItems: itemCount > 0,
                              );
                            } else {
                              return _cardListSliver(
                                SliverList(
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final item = items[index];
                                      return KeyedSubtree(
                                        key: ValueKey<int>(item.conceptId),
                                        child: itemBuilder(item, index == 0),
                                      );
                                    },
                                    childCount: items.length,
                                    addAutomaticKeepAlives: false,
                                    findChildIndexCallback: (key) {
                                      if (key is! ValueKey<int>) return null;
                                      final index = items.indexWhere(
                                        (item) => item.conceptId == key.value,
                                      );
                                      return index < 0 ? null : index;
                                    },
                                  ),
                                ),
                                hasItems: items.isNotEmpty,
                              );
                            }
                          },
                        ),
                      ),
                    if (!waitingForCards && !showCardPlaceholders && !hasItems)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: controller.searchQuery.isNotEmpty
                            ? const DictionaryEmptySearchView()
                            : DictionaryEmptyView(
                                extraBottomSpacing: compactHubLayout ? 90 : 0,
                              ),
                      ),
                    if (isLoggedIn && controller.isLoadingMore)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      ),
                    if (showPublicIslandsTail)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 54, 16, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                AppLocalizations.of(context)!
                                    .cardsAddMoreFromCommunityDecks,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.72),
                                    ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              const CommunityDecksCardSection(),
                            ],
                          ),
                        ),
                      ),
                    if (!isLoggedIn && _displayItems(controller).isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding:
                              const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0),
                          child: Center(
                            child: LoginPromptBanner(
                              message: AppLocalizations.of(context)!
                                  .dictionaryLogInToBrowseCards,
                              onTap: onNavigateToProfile,
                            ),
                          ),
                        ),
                      ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height:
                            (showPublicIslandsTail ? 120 : 16) + bottomInset,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: showLanguageSwitchIndicator ? 1 : 0,
                  duration: const Duration(milliseconds: 120),
                  child: const SafeArea(
                    bottom: false,
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                ),
              ),
            ),
            Positioned(
              // In line with the edge of Apple's floating bar.
              right: 20,
              bottom: MediaQuery.of(context).padding.bottom + 12,
              // Floating buttons stay in front of a turning card.
              child: AboveTurningCards(
                child: ValueListenableBuilder<double>(
                  valueListenable: fabOpacityListenable,
                  builder: (context, fabOpacity, child) {
                    return IgnorePointer(
                      ignoring: fabOpacity <= 0,
                      child: Opacity(
                        opacity: fabOpacity.clamp(0.0, 1.0),
                        child: child,
                      ),
                    );
                  },
                  child: DictionaryFabButtons(
                    filterButtonKey: filterButtonKey,
                    exportButtonKey: tutorialExportKey,
                    flashcardStackModeButtonKey: flashcardStackModeButtonKey,
                    createButtonKey: createButtonKey,
                    onFilteringPressed: onFilterPressed,
                    showFilterFab: isLoggedIn && onFilterPressed != null,
                    showFlashcardStackFab: compactHubLayout && isLoggedIn,
                    flashcardsTestingMode: flashcardsTestingMode,
                    onFlashcardStackModePressed: onFlashcardStackModePressed,
                    flashcardStackFabLearningTooltip:
                        AppLocalizations.of(context)!
                            .dictionaryCardsFabLearningMode,
                    flashcardStackFabTestingTooltip:
                        AppLocalizations.of(context)!
                            .dictionaryCardsFabTestingMode,
                    onExportPressed: onExportPressed,
                    isLoadingExport: isLoadingExport,
                    onCreatePressed: onCreatePressed,
                    createFabTooltip: AppLocalizations.of(context)!.navCreate,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lightweight stand-in so off-screen dictionary cards are not built until visible.
class DictionaryCardDeferredPlaceholder extends StatelessWidget {
  const DictionaryCardDeferredPlaceholder({super.key});

  static const double height = 220;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: dictionaryCardRowPadding().add(
        const EdgeInsets.symmetric(horizontal: kDictionaryCardHorizontalMargin),
      ),
      child: SizedBox(
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.colorScheme.outline.withValues(alpha: 0.16),
            ),
          ),
        ),
      ),
    );
  }
}
