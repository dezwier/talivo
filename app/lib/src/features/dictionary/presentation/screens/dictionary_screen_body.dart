import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/presentation/cards_list_settled.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_fab_buttons.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/views/dictionary_empty_view.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/views/dictionary_empty_search_view.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';
import 'package:archipelago/src/common_widgets/offline_note.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_loading_placeholder.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';

/// Body of the Cards screen of Words or Phrases: the header, then the cards as a grid of small cards
/// ([WordCardGridSliver], [tileBuilder]), the empty and loading states, and the floating
/// buttons. [fullCards] (the full cards opened from a small one) lies over all of it.
class DictionaryScreenBody extends StatelessWidget {
  final ScrollController scrollController;
  final GlobalKey<ScaffoldState> scaffoldKey;
  final DictionaryController controller;
  final GlobalKey filterButtonKey;
  final GlobalKey createButtonKey;
  final bool isLoggedIn;

  /// No connection: nothing that adds cards is shown.
  final bool readOnly;
  final RefreshCallback onRefresh;
  final VoidCallback? onFilterPressed;
  final VoidCallback? onNavigateToProfile;

  /// The words shown, in order.
  final List<PairedDictionaryItem> items;

  /// The small card of `items[index]`.
  final IndexedWidgetBuilder tileBuilder;

  /// The full cards, while they are open.
  final Widget? fullCards;
  final bool showLanguageSwitchIndicator;
  final Widget? hubHeader;
  final bool deferConceptLoadUntilVisible;
  final bool conceptsLoadStarted;
  final bool conceptsLoadCompleted;

  /// Opacity of the floating buttons (hidden during a language switch).
  /// A listenable so their fades do not rebuild the grid.
  final ValueListenable<double> fabOpacityListenable;
  final VoidCallback? onCreatePressed;

  const DictionaryScreenBody({
    super.key,
    required this.scrollController,
    required this.scaffoldKey,
    required this.controller,
    required this.filterButtonKey,
    required this.createButtonKey,
    required this.isLoggedIn,
    this.readOnly = false,
    required this.onRefresh,
    this.onFilterPressed,
    this.onNavigateToProfile,
    required this.items,
    required this.tileBuilder,
    this.fullCards,
    required this.showLanguageSwitchIndicator,
    this.hubHeader,
    this.deferConceptLoadUntilVisible = false,
    this.conceptsLoadStarted = true,
    this.conceptsLoadCompleted = true,
    required this.fabOpacityListenable,
    this.onCreatePressed,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final waitingForCards = deferConceptLoadUntilVisible &&
        (!conceptsLoadStarted || (isLoggedIn && !conceptsLoadCompleted));
    final hasItems = items.isNotEmpty;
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
    CardsListSettled.report(
      controller.kind,
      settled: cardsListSettledFor(
        isLoggedIn: isLoggedIn,
        loadCompleted: conceptsLoadCompleted,
        isLoading: controller.isLoading,
        languageSwitching: showLanguageSwitchIndicator,
      ),
    );
    final showPublicIslandsTail = !readOnly &&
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
              child: CustomScrollView(
                controller: scrollController,
                cacheExtent: 250,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (hubHeader != null) SliverToBoxAdapter(child: hubHeader),
                  const SliverToBoxAdapter(child: OfflineNote()),
                  if (showCardPlaceholders)
                    DictionaryCardsLoadingSliver(kind: controller.kind)
                  else if (hasItems)
                    DictionaryCardsFadeIn(
                      key: const ValueKey<String>('dictionary-card-list'),
                      sliver: WordCardGridSliver(kind: controller.kind, itemCount: items.length, tileBuilder: tileBuilder),
                    ),
                  if (!waitingForCards && !showCardPlaceholders && !hasItems)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: controller.searchQuery.isNotEmpty
                          ? const DictionaryEmptySearchView()
                          : DictionaryEmptyView(kind: controller.kind, extraBottomSpacing: 90, readOnly: readOnly),
                    ),
                  // There for as long as more cards exist, so a page that starts or lands
                  // never moves the list; pages are fetched ahead, so it is rarely reached.
                  // Without a connection no page comes.
                  if (!readOnly && isLoggedIn && hasItems && !showCardPlaceholders && controller.hasNextPage)
                    const SliverToBoxAdapter(
                      child: SizedBox(
                        height: 68,
                        child: Center(child: CircularProgressIndicator()),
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
                              l10n.cardsAddMoreFromCommunityDecks,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            CommunityDecksCardSection(kind: controller.kind),
                          ],
                        ),
                      ),
                    ),
                  if (!isLoggedIn && hasItems)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0),
                        child: Center(
                          child: LoginPromptBanner(
                            message: l10n.dictionaryLogInToBrowseCards,
                            onTap: onNavigateToProfile,
                          ),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(height: (showPublicIslandsTail ? 120 : 16) + bottomInset),
                  ),
                ],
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
            CardsFloatingButtons(
              covered: fullCards != null,
              children: [
                ValueListenableBuilder<double>(
                  valueListenable: fabOpacityListenable,
                  builder: (context, fabOpacity, child) => IgnorePointer(
                    ignoring: fabOpacity <= 0,
                    child: Opacity(opacity: fabOpacity.clamp(0.0, 1.0), child: child),
                  ),
                  child: DictionaryFabButtons(
                    filterButtonKey: filterButtonKey,
                    createButtonKey: createButtonKey,
                    onFilteringPressed: isLoggedIn ? onFilterPressed : null,
                    filterActive: controller.searchQuery.trim().isNotEmpty,
                    showViewButton: isLoggedIn,
                    onCreatePressed: readOnly ? null : onCreatePressed,
                    createFabTooltip: l10n.navCreate,
                  ),
                ),
              ],
            ),
            if (fullCards != null) Positioned.fill(child: fullCards!),
          ],
        ),
      ),
    );
  }
}
