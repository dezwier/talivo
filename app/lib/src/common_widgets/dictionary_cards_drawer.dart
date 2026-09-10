import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_local_concept_sync.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/dictionary_card_remote_actions.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer_content.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
  });

  @override
  State<DictionaryCardsDrawer> createState() => _DictionaryCardsDrawerState();
}

class _DictionaryCardsDrawerState extends State<DictionaryCardsDrawer> {
  static const int _pageSize = 20;

  final List<PairedDictionaryItem> _items = <PairedDictionaryItem>[];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasNextPage = false;
  int _currentPage = 1;
  String? _errorMessage;
  int? _totalItems;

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
  ) async {
    final result = await showEditConceptDrawer(
      context,
      item,
      onDelete: _handleDelete,
    );

    if (result?.success != true || !mounted) return;
    final savedResult = result!;
    onEditDoneWithoutRegen?.call();
    if (mounted) {
      AppSnackbar.showSuccess(
        context,
        savedResult.closeMessage.isNotEmpty
            ? savedResult.closeMessage
            : 'Changes saved.',
        duration: const Duration(seconds: 4),
      );
    }
    if (mounted) {
      await _refreshConceptItem(item.conceptId);
    }
    if (savedResult.hadLemmaMutations) {
      if (!mounted) return;
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      final notificationStore =
          Provider.of<UserNotificationStore>(context, listen: false);
      processingStore.addEditInProgress(item.conceptId);
      runEditGenerationInBackground(
        result: savedResult,
        conceptId: item.conceptId,
        userId: item.userId,
      ).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
        if (!mounted) return;
        notificationStore.refreshInBackground(
          authenticatedUserId: widget.currentUser.id,
        );
        _refreshConceptItem(item.conceptId);
      });
    }
  }

  Future<void> _handleDelete(PairedDictionaryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );

    if (confirmed == true && mounted) {
      try {
        final conceptId = item.conceptId;
        await DictionaryService.instance.deleteConcept(conceptId: conceptId);
        if (!mounted) return;
        final processingStore =
            Provider.of<CardProcessingStore>(context, listen: false);
        await DictionaryLocalConceptSync.onConceptDeleted(
          conceptId: conceptId,
          userId: widget.currentUser.id,
          processingStore: processingStore,
        );
        FilterSheetTopicCountsRefresh.request(
          userId: widget.currentUser.id,
        );
        await _loadDictionaryItems();
        if (!mounted) return;
        final navigator = Navigator.of(context);
        await navigator.maybePop();
        if (!mounted) return;
        await navigator.maybePop();
        if (!mounted) return;
        AppSnackbar.showSuccess(
          context,
          AppLocalizations.of(context)!.topicsTranslationDeletedSuccess,
        );
      } catch (e) {
        if (!mounted) return;
        AppSnackbar.showError(
          context,
          '${AppLocalizations.of(context)!.topicsTranslationDeleteFailed}: ${e.toString()}',
        );
      }
    }
  }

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
        userId: widget.dictionaryUserId,
        nativeLanguageCode: widget.currentUser.langNative.trim().toLowerCase(),
      );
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
      if (!mounted) return;
      setState(() {
        _items[index] = updated;
      });
    } catch (e, st) {
      debugPrint('Failed to refresh single drawer item: $e\n$st');
      await _loadDictionaryItems();
    }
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
              Flexible(
                child: DictionaryItemsDrawerContent(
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
                  onRefreshConcept: _refreshConceptItem,
                  onGenerateMissingLemma: (conceptId, languageCode) =>
                      generateMissingLemmaForLanguage(
                    context,
                    conceptId: conceptId,
                    languageCode: languageCode,
                    refreshConcept: _refreshConceptItem,
                  ),
                  canEditCardsInTopic: widget.canEditCards,
                  showShareRequestActions: false,
                  emptyTitle: widget.emptyTitle,
                  emptyHint: widget.emptyHint,
                ),
              ),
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
      ),
    ),
  );
}
