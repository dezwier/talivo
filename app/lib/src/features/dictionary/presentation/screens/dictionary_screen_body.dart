import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_fab_buttons.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_empty_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_empty_search_state.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';

/// Body of the dictionary screen: Scaffold with RefreshIndicator, CustomScrollView (header, title row, list, empty, loading more), and FAB.
class DictionaryScreenBody extends StatelessWidget {
  final ScrollController scrollController;
  final GlobalKey<ScaffoldState> scaffoldKey;
  final DictionaryController controller;
  final LanguageVisibilityManager languageVisibilityManager;
  final bool showDescription;
  final bool showExtraInfo;
  final bool showConceptInfo;
  final int? generatePreviewCardCount;
  final bool isLoadingConcepts;
  final bool isLoadingExport;
  final GlobalKey filterButtonKey;
  final GlobalKey tutorialFirstCardKey;
  final GlobalKey tutorialConceptInfoKey;
  final GlobalKey tutorialLemmasKey;
  final GlobalKey tutorialGenerateKey;
  final GlobalKey tutorialExportKey;
  final String phraseCountText;
  final RefreshCallback onRefresh;
  final VoidCallback onFilterPressed;
  final VoidCallback onGeneratePressed;
  final VoidCallback? onExportPressed;
  final VoidCallback onStartTutorial;
  final Widget Function(PairedDictionaryItem item, bool isFirstCard) itemBuilder;

  const DictionaryScreenBody({
    super.key,
    required this.scrollController,
    required this.scaffoldKey,
    required this.controller,
    required this.languageVisibilityManager,
    required this.showDescription,
    required this.showExtraInfo,
    required this.showConceptInfo,
    required this.generatePreviewCardCount,
    required this.isLoadingConcepts,
    required this.isLoadingExport,
    required this.filterButtonKey,
    required this.tutorialFirstCardKey,
    required this.tutorialConceptInfoKey,
    required this.tutorialLemmasKey,
    required this.tutorialGenerateKey,
    required this.tutorialExportKey,
    required this.phraseCountText,
    required this.onRefresh,
    required this.onFilterPressed,
    required this.onGeneratePressed,
    this.onExportPressed,
    required this.onStartTutorial,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: scaffoldKey,
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Stack(
          children: [
            RefreshIndicator(
              onRefresh: onRefresh,
              child: CustomScrollView(
                controller: scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: ScreenHeader(
                      title: AppLocalizations.of(context)!.navDictionary,
                      description:
                          AppLocalizations.of(context)!.dictionaryScreenDescription,
                      icon: Icons.book_rounded,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 4.0),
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
                          const Spacer(),
                          IconButton(
                            icon: Icon(
                              Icons.info_outline,
                              size: 20,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            ),
                            onPressed: onStartTutorial,
                            style: IconButton.styleFrom(
                              padding: const EdgeInsets.all(4),
                              minimumSize: const Size(32, 32),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            tooltip: AppLocalizations.of(context)!
                                .dictionaryHowToUseDictionary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (controller.filteredItems.isNotEmpty)
                    SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final screenWidth = MediaQuery.of(context).size.width;
                        final isWideScreen = screenWidth >= 1024;
                        if (isWideScreen) {
                          final itemCount = controller.filteredItems.length;
                          final rowCount = (itemCount + 1) ~/ 2;
                          return SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final firstIndex = index * 2;
                                final secondIndex = firstIndex + 1;
                                final hasSecond = secondIndex < itemCount;
                                final isFirstCard = firstIndex == 0;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16.0, vertical: 0),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: itemBuilder(
                                          controller.filteredItems[firstIndex],
                                          isFirstCard,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: hasSecond
                                            ? itemBuilder(
                                                controller
                                                    .filteredItems[secondIndex],
                                                false,
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              childCount: rowCount,
                            ),
                          );
                        } else {
                          return SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final item = controller.filteredItems[index];
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16.0),
                                  child: itemBuilder(item, index == 0),
                                );
                              },
                              childCount: controller.filteredItems.length,
                            ),
                          );
                        }
                      },
                    ),
                  if (controller.filteredItems.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: controller.searchQuery.isNotEmpty
                          ? const DictionaryEmptySearchState()
                          : const DictionaryEmptyState(),
                    ),
                  if (controller.isLoadingMore)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(16.0),
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                        height: 16 + MediaQuery.of(context).padding.bottom),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 12,
              bottom: MediaQuery.of(context).padding.bottom + 12,
              child: DictionaryFabButtons(
                filterButtonKey: filterButtonKey,
                generateButtonKey: tutorialGenerateKey,
                exportButtonKey: tutorialExportKey,
                onFilteringPressed: onFilterPressed,
                showGenerateFab: generatePreviewCardCount != null &&
                    generatePreviewCardCount! > 0,
                onGenerateLemmasPressed: onGeneratePressed,
                onExportPressed: onExportPressed,
                isLoadingConcepts: isLoadingConcepts,
                isLoadingExport: isLoadingExport,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
