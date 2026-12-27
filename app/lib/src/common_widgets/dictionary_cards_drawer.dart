import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/concept_edit_actions.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/word_card_tile.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer_content.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';

class DictionaryCardsDrawer extends StatefulWidget {
  final String title;
  final int? totalItemsLabel;
  final String? subtitle;
  final Color? titleDotColor;
  final User currentUser;
  final int? dictionaryUserId;
  final List<int> topicIds;
  final bool includeWithoutTopic;
  final String? leitnerBins;
  final String? learningStatus;
  final String? cardKinds;
  final String? wordTypes;
  final String? search;
  final int? hasImages;
  final int? hasAudio;
  final int? isComplete;
  final bool canEditCards;
  final ScrollController? scrollController;
  final String? emptyTitle;
  final String? emptyHint;

  /// The cards as the Cards tab's grid of small cards ([WordCardTile]), a tap opening the full
  /// cards over it at that one ([CardStackView]); false lists the full cards.
  final bool grid;

  const DictionaryCardsDrawer({
    super.key,
    required this.title,
    required this.currentUser,
    this.totalItemsLabel,
    this.subtitle,
    this.titleDotColor,
    this.dictionaryUserId,
    this.topicIds = const <int>[],
    this.includeWithoutTopic = false,
    this.leitnerBins,
    this.learningStatus,
    this.cardKinds,
    this.wordTypes,
    this.search,
    this.hasImages,
    this.hasAudio,
    this.isComplete,
    this.canEditCards = false,
    this.scrollController,
    this.emptyTitle,
    this.emptyHint,
    this.grid = false,
  });

  static const gridKey = 'dictionary-cards-drawer-grid';

  @override
  State<DictionaryCardsDrawer> createState() => _DictionaryCardsDrawerState();
}

class _DictionaryCardsDrawerState extends State<DictionaryCardsDrawer> {
  /// A page: full cards, or the small cards of a grid.
  int get _pageSize => widget.grid ? 60 : 20;

  /// The card whose full card is open over the grid.
  int? _openConceptId;
  final CardGridAnchors<int> _tileAnchors = CardGridAnchors<int>();

  final List<PairedDictionaryItem> _items = <PairedDictionaryItem>[];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasNextPage = false;
  int _currentPage = 1;
  String? _errorMessage;
  int? _totalItems;
  /// Bumped by each full reload; a page that comes back for an older one is dropped.
  int _loadGeneration = 0;

  late final Map<String, bool> _languageVisibility;
  late final List<String> _languagesToShow;

  @override
  void initState() {
    super.initState();
    _setupLanguages();
    _loadDictionaryItems();
  }

  void _setupLanguages() {
    final nativeLang = widget.currentUser.langNative;
    final learningLang = widget.currentUser.langLearning;
    _languagesToShow = <String>[];
    _languageVisibility = <String, bool>{};

    if (nativeLang.isNotEmpty) {
      _languagesToShow.add(nativeLang);
      _languageVisibility[nativeLang] = true;
    }
    if (learningLang != null &&
        learningLang.isNotEmpty &&
        learningLang != nativeLang) {
      _languagesToShow.add(learningLang);
      _languageVisibility[learningLang] = true;
    }
    if (_languagesToShow.isEmpty) {
      _languagesToShow.add('en');
      _languageVisibility['en'] = true;
    }
  }

  Future<void> _loadDictionaryItems({bool loadMore = false}) async {
    if (loadMore && (!_hasNextPage || _isLoadingMore)) return;
    final generation = loadMore ? _loadGeneration : ++_loadGeneration;
    setState(() {
      if (loadMore) {
        _isLoadingMore = true;
      } else {
        _isLoading = true;
        _items.clear();
        _currentPage = 1;
      }
      _errorMessage = null;
    });

    try {
      final result = await DictionaryService.instance.getDictionary(
        userId: widget.dictionaryUserId,
        page: loadMore ? _currentPage + 1 : 1,
        pageSize: _pageSize,
        sortBy: 'alphabetical',
        visibleLanguageCodes: _languagesToShow,
        topicIds: widget.topicIds,
        includeWithoutTopic: widget.includeWithoutTopic,
        leitnerBins: widget.leitnerBins,
        learningStatus: widget.learningStatus,
        cardKinds: widget.cardKinds,
        wordTypes: widget.wordTypes,
        search: widget.search,
        hasImages: widget.hasImages,
        hasAudio: widget.hasAudio,
        isComplete: widget.isComplete,
        includeTotalCount: !loadMore,
      );
      final itemsData = result['items'] as List<dynamic>;
      final newItems = itemsData
          .map((json) =>
              PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();

      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        if (loadMore) {
          _items.addAll(newItems);
          _currentPage += 1;
        } else {
          _items
            ..clear()
            ..addAll(newItems);
          _totalItems = result['total'] as int?;
          _currentPage = 1;
        }
        _hasNextPage = result['has_next'] as bool? ?? false;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _errorMessage = toFriendlyNetworkMessage(
          e,
          fallback: AppLocalizations.of(context)!.topicsErrorLoadingItems,
        );
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  /// Fetches a single concept and replaces it in-place in [_items].
  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    await _refreshConceptItem(item.conceptId);
  }

  Future<void> _handleEdit(
    PairedDictionaryItem item,
    void Function()? onEditDoneWithoutRegen,
  ) =>
      editConceptWithFeedback(
        context,
        item,
        onDelete: _handleDelete,
        refresh: () => _refreshConceptItem(item.conceptId),
        onEditDoneWithoutRegen: onEditDoneWithoutRegen,
        notifyUserId: widget.currentUser.id,
      );

  Future<void> _handleDelete(PairedDictionaryItem item) =>
      confirmAndDeleteConcept(
        context,
        item,
        userId: widget.currentUser.id,
        onDeleted: () async {
          FilterSheetTopicCountsRefresh.request(userId: widget.currentUser.id);
          await _loadDictionaryItems();
        },
      );

  Future<void> _refreshConceptItem(int conceptId) async {
    try {
      PairedDictionaryItem? existingItem;
      for (final item in _items) {
        if (item.conceptId == conceptId) {
          existingItem = item;
          break;
        }
      }
      final result = await DictionaryService.instance.getConceptById(
        conceptId: conceptId,
        visibleLanguageCodes: _languagesToShow,
        nativeLanguageCode: widget.currentUser.langNative.trim().toLowerCase(),
      );
      if (!mounted) return;
      final itemJson = result['item'] as Map<String, dynamic>?;
      if (itemJson == null) {
        await _loadDictionaryItems();
        return;
      }
      if ((itemJson['user_id'] as int?) == null &&
          existingItem?.userId != null) {
        itemJson['user_id'] = existingItem!.userId;
      }
      final incomingTopics = itemJson['topics'] as List<dynamic>?;
      if (incomingTopics == null &&
          existingItem != null &&
          existingItem.topics.isNotEmpty) {
        itemJson['topics'] = existingItem.topics;
      }
      final updated = PairedDictionaryItem.fromJson(itemJson);
      final index = _items.indexWhere((e) => e.conceptId == conceptId);
      if (index < 0) {
        await _loadDictionaryItems();
        return;
      }
      setState(() {
        _items[index] = updated;
      });
    } catch (e, st) {
      debugPrint('Failed to refresh single drawer item: $e\n$st');
      if (!mounted) return;
      await _loadDictionaryItems();
    }
  }

  Widget _content() {
    final content = DictionaryItemsDrawerContent(
      isLoading: _isLoading,
      errorMessage: _errorMessage,
      items: _items,
      hasNextPage: _hasNextPage,
      isLoadingMore: _isLoadingMore,
      languageVisibility: _languageVisibility,
      languagesToShow: _languagesToShow,
      scrollController: widget.scrollController,
      currentUser: widget.currentUser,
      onRetry: _loadDictionaryItems,
      onLoadMore: () => _loadDictionaryItems(loadMore: true),
      onEdit: _handleEdit,
      onDelete: _handleDelete,
      onItemUpdated: _handleItemUpdated,
      canEditCardsInTopic: widget.canEditCards,
      showShareRequestActions: false,
      emptyTitle: widget.emptyTitle,
      emptyHint: widget.emptyHint,
    );
    // Loading, failed and empty read the same in both.
    if (!widget.grid || _items.isEmpty) return content;
    final open = _items.indexWhere((item) => item.conceptId == _openConceptId);
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 600) {
              _loadDictionaryItems(loadMore: true);
            }
            return false;
          },
          child: ListenableBuilder(
            listenable: CardsView.instance,
            builder: (context, _) => CustomScrollView(
              key: const ValueKey<String>(DictionaryCardsDrawer.gridKey),
              controller: widget.scrollController,
              slivers: [
                WordCardGridSliver(
                  itemCount: _items.length,
                  tileBuilder: (context, index) {
                    final item = _items[index];
                    return _tileAnchors.anchor(
                      item.conceptId,
                      WordCardTile(
                        item: item,
                        nativeLanguage: widget.currentUser.langNative,
                        learningLanguage: widget.currentUser.langLearning,
                        test: CardsView.instance.test,
                        onTap: () => setState(() => _openConceptId = item.conceptId),
                      ),
                    );
                  },
                ),
                if (_hasNextPage)
                  const SliverToBoxAdapter(
                    child: SizedBox(height: 68, child: Center(child: CircularProgressIndicator())),
                  ),
                SliverToBoxAdapter(child: SizedBox(height: 16 + MediaQuery.paddingOf(context).bottom)),
              ],
            ),
          ),
        ),
        if (open >= 0)
          CardStackView(
            key: ValueKey<int>(_openConceptId!),
            itemCount: _items.length,
            initialIndex: open,
            onClose: () => setState(() => _openConceptId = null),
            onNearEnd: () => _loadDictionaryItems(loadMore: true),
            tileRectOf: (index) => _tileAnchors.rectOf(index < _items.length ? _items[index].conceptId : null),
            onReveal: (index) {
              if (index < _items.length) {
                _tileAnchors.reveal(_items[index].conceptId, order: [for (final item in _items) item.conceptId]);
              }
            },
            // As wide as a phone's card on a wider screen.
            itemBuilder: (context, index) => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: content.buildItem(context, _items[index]),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (widget.titleDotColor != null) ...[
                          Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: widget.titleDotColor,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  widget.title,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                (widget.totalItemsLabel ?? _totalItems ?? 0)
                                    .toString(),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.55),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (widget.subtitle != null &&
                        widget.subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        widget.subtitle!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.7),
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(child: _content()),
            ],
          ),
        );
      },
    );
  }
}

void showDictionaryCardsDrawer({
  required BuildContext context,
  required String title,
  required User currentUser,
  int? totalItemsLabel,
  String? subtitle,
  Color? titleDotColor,
  int? dictionaryUserId,
  List<int> topicIds = const <int>[],
  bool includeWithoutTopic = false,
  String? leitnerBins,
  String? learningStatus,
  String? cardKinds,
  String? wordTypes,
  String? search,
  int? hasImages,
  int? hasAudio,
  int? isComplete,
  bool canEditCards = false,
  String? emptyTitle,
  String? emptyHint,
  bool grid = false,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => DictionaryCardsDrawer(
        title: title,
        currentUser: currentUser,
        totalItemsLabel: totalItemsLabel,
        subtitle: subtitle,
        titleDotColor: titleDotColor,
        dictionaryUserId: dictionaryUserId,
        topicIds: topicIds,
        includeWithoutTopic: includeWithoutTopic,
        leitnerBins: leitnerBins,
        learningStatus: learningStatus,
        cardKinds: cardKinds,
        wordTypes: wordTypes,
        search: search,
        hasImages: hasImages,
        hasAudio: hasAudio,
        isComplete: isComplete,
        canEditCards: canEditCards,
        scrollController: scrollController,
        emptyTitle: emptyTitle,
        emptyHint: emptyHint,
        grid: grid,
      ),
    ),
  );
}
