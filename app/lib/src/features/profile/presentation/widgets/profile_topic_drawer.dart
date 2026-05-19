import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart'
    show TopicService, topicIconAlreadyUsed, duplicateTopicIconErrorMessage;
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_local_concept_sync.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/dictionary_card_remote_actions.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_share_drawer.dart'
    show TopicShareContent;
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_counts_refresh_notifier.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart'
    show showUserProfileDrawer;
import 'package:archipelago/src/features/profile/presentation/widgets/topic_edit_sheet.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer_header.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_island_remove_confirm_dialog.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer_content.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer_helpers.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/export_flashcards_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';

part 'profile_topic_drawer_actions.dart';

class _DeleteTopicDialogResult {
  final bool confirmed;
  final bool deleteCardsInTopic;

  const _DeleteTopicDialogResult({
    required this.confirmed,
    required this.deleteCardsInTopic,
  });
}

class TopicDrawer extends StatefulWidget {
  final Topic topic;
  final User currentUser;
  final ValueChanged<Topic>? onTopicUpdated;
  final bool openSettingsOnOpen;

  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when content is at top dismisses the sheet.
  final ScrollController? scrollController;

  const TopicDrawer({
    super.key,
    required this.topic,
    required this.currentUser,
    this.onTopicUpdated,
    this.scrollController,
    this.openSettingsOnOpen = false,
  });

  @override
  State<TopicDrawer> createState() => _TopicDrawerState();
}

class _TopicDrawerState extends State<TopicDrawer> {
  List<PairedDictionaryItem> _items = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;
  int _currentPage = 1;
  bool _hasNextPage = false;
  int? _totalItems; // Total count of items for this topic (null until loaded)
  static const int _pageSize = 20;

  // Language visibility setup
  final Map<String, bool> _languageVisibility = {};
  List<String> _languagesToShow = [];

  // Topic editing state
  final _editTitleController = TextEditingController();
  final _editDescriptionController = TextEditingController();
  final _editIconController = TextEditingController();
  String? _editVisibility;
  bool _isUpdating = false;
  bool _isDeleting = false;
  bool _isSubscribing = false;
  bool _isHandlingShareRequest = false;
  Topic? _currentTopic; // Track current topic (may be updated)

  void _mutateState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _currentTopic = widget.topic;
    _setupLanguages();
    _loadDictionaryItems();
    if (widget.openSettingsOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _currentTopic != null) {
          _handleSettingsTap();
        }
      });
    }
  }

  @override
  void dispose() {
    _editTitleController.dispose();
    _editDescriptionController.dispose();
    _editIconController.dispose();
    super.dispose();
  }

  void _setupLanguages() {
    // Set up language visibility based on user's native and learning languages
    final nativeLang = widget.currentUser.langNative;
    final learningLang = widget.currentUser.langLearning;

    _languagesToShow = [];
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

    // If no languages set, default to English
    if (_languagesToShow.isEmpty) {
      _languagesToShow = ['en'];
      _languageVisibility['en'] = true;
    }
  }

  Future<void> _loadDictionaryItems({bool loadMore = false}) async {
    if (loadMore && !_hasNextPage) return;
    if (loadMore && _isLoadingMore) return;

    setState(() {
      if (loadMore) {
        _isLoadingMore = true;
      } else {
        _isLoading = true;
        _currentPage = 1;
        _items = [];
      }
      _errorMessage = null;
    });

    try {
      // For public topics and pending private shares, use topic creator's user_id
      // so recipients can preview cards before accepting.
      // For other private cases, show current user's cards.
      final isPendingSharePreview = _currentTopic!.visibility == 'private' &&
          _currentTopic!.userShareStatus == 'pending';
      final userId =
          (_currentTopic!.visibility == 'public' || isPendingSharePreview)
              ? _currentTopic!.createdByUserId
              : widget.currentUser.id;

      final result = await DictionaryService.instance.getDictionary(
        userId: userId,
        page: loadMore ? _currentPage + 1 : 1,
        pageSize: _pageSize,
        sortBy: 'alphabetical',
        visibleLanguageCodes: _languagesToShow,
        topicIds: [_currentTopic!.id],
        includeWithoutTopic: false,
      );

      final List<dynamic> itemsData = result['items'] as List<dynamic>;
      final newItems = itemsData
          .map((json) =>
              PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
          .toList();

      setState(() {
        if (loadMore) {
          _items.addAll(newItems);
          _currentPage++;
        } else {
          _items = newItems;
          _currentPage = 1;
          _totalItems = result['total'] as int?;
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
  /// Falls back to a full reload only if the item is not in the list or the
  /// request fails.
  Future<void> _refreshConceptItem(int conceptId) async {
    try {
      PairedDictionaryItem? existingItem;
      for (final item in _items) {
        if (item.conceptId == conceptId) {
          existingItem = item;
          break;
        }
      }
      final isPendingSharePreview = _currentTopic!.visibility == 'private' &&
          _currentTopic!.userShareStatus == 'pending';
      final userId =
          (_currentTopic!.visibility == 'public' || isPendingSharePreview)
              ? _currentTopic!.createdByUserId
              : widget.currentUser.id;
      final result = await DictionaryService.instance.getConceptById(
        conceptId: conceptId,
        visibleLanguageCodes: _languagesToShow,
        userId: userId,
        nativeLanguageCode:
            widget.currentUser.langNative.trim().toLowerCase(),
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
      // Only merge when the payload has no `topics` key. Empty list means the
      // concept truly has no topics; do not resurrect stale UI from [existingItem].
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
      debugPrint('Failed to refresh single topic item: $e\n$st');
      await _loadDictionaryItems();
    }
  }

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    await _refreshConceptItem(item.conceptId);
  }

  Future<void> _handleEdit(PairedDictionaryItem item,
      void Function()? onEditDoneWithoutRegen) async {
    final result = await showEditConceptDrawer(
      context,
      item,
      onDelete: _handleDelete,
    );

    if (result?.success != true || !context.mounted) return;
    final savedResult = result!;
    onEditDoneWithoutRegen?.call();
    if (context.mounted) {
      AppSnackbar.showSuccess(
        context,
        savedResult.closeMessage.isNotEmpty
            ? savedResult.closeMessage
            : 'Changes saved.',
        duration: const Duration(seconds: 4),
      );
    }
    if (context.mounted) {
      await _refreshConceptItem(item.conceptId);
    }
    if (savedResult.hadLemmaMutations) {
      if (!context.mounted) return;
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      processingStore.addEditInProgress(item.conceptId);
      runEditGenerationInBackground(
        result: savedResult,
        conceptId: item.conceptId,
        userId: item.userId,
      ).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
        if (context.mounted) {
          Provider.of<UserNotificationStore>(context, listen: false)
              .refreshInBackground(authenticatedUserId: widget.currentUser.id);
          _refreshConceptItem(item.conceptId);
        }
      });
    }
  }

  Future<void> _handleDelete(PairedDictionaryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );

    if (confirmed == true && context.mounted) {
      try {
        // Delete the item by calling the API
        final conceptId = item.conceptId;
        await DictionaryService.instance.deleteConcept(conceptId: conceptId);
        if (!context.mounted) return;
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

        // Refresh the dictionary items
        await _loadDictionaryItems();

        if (!context.mounted) return;
        final navigator = Navigator.of(context);
        // Close edit + concept drawers when delete originated from edit.
        await navigator.maybePop();
        if (!context.mounted) return;
        await navigator.maybePop();
        if (!context.mounted) return;
        AppSnackbar.showSuccess(context,
            AppLocalizations.of(context)!.topicsTranslationDeletedSuccess);
      } catch (e) {
        if (!context.mounted) return;
        AppSnackbar.showError(context,
            '${AppLocalizations.of(context)!.topicsTranslationDeleteFailed}: ${e.toString()}');
      }
    }
  }

  bool _canShareTopic(Topic topic) {
    return topic.visibility == 'private' &&
        widget.currentUser.isAdmin &&
        topic.createdByUserId == widget.currentUser.id;
  }

  bool _canEditTopic(Topic topic) {
    final isViewerOnlySharedRecipient = topic.visibility == 'private' &&
        topic.userShareStatus == 'accepted' &&
        removeSharedTopicCallback(
              topic: topic,
              onRemoveSharedTopic: _handleRemoveSharedTopic,
              currentUserId: widget.currentUser.id,
            ) !=
            null &&
        topic.userTopicOwner != true;
    return (topic.userTopicOwner == true ||
            topic.createdByUserId == widget.currentUser.id) &&
        !isViewerOnlySharedRecipient &&
        topic.userShareStatus != 'pending';
  }

  String _settingsTopicTypeLabel(Topic topic) {
    if (topic.visibility == 'public') return 'Community deck';
    final isSharedWithCurrentUser = topic.userShared == true &&
        topic.createdByUserId != widget.currentUser.id;
    if (isSharedWithCurrentUser) {
      final role = topic.userTopicOwner == true ? 'co-owner' : 'viewer';
      return 'Topic deck shared with you as $role';
    }
    return 'Your topic deck';
  }

  User? _topicCreatorForProfile(Topic topic) {
    if (topic.createdByUser != null) return topic.createdByUser;
    if (topic.createdByUserId == widget.currentUser.id) {
      return widget.currentUser;
    }
    return null;
  }

  Widget? _settingsTopicTypeLeading(Topic topic) {
    final shouldShowCreator = topic.visibility == 'public' ||
        (topic.visibility == 'private' &&
            topic.userShared == true &&
            topic.createdByUserId != widget.currentUser.id);
    if (!shouldShowCreator) return null;
    final creator = _topicCreatorForProfile(topic);
    if (creator == null) return null;
    final imageUrl = resolveCreatorImageUrl(topic.createdByImageUrl) ??
        resolveCreatorImageUrl(creator.imageUrl);
    return GestureDetector(
      onTap: () {
        showUserProfileDrawer(
          context: context,
          viewedUser: creator,
          currentUser: widget.currentUser,
        );
      },
      behavior: HitTestBehavior.opaque,
      child: CircleAvatar(
        radius: 11,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
        child: imageUrl == null
            ? Icon(Icons.person,
                size: 13, color: Theme.of(context).colorScheme.onSurface)
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topic = _currentTopic!;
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
              TopicDrawerHeader(
                topic: topic,
                currentUser: widget.currentUser,
                totalItems: _totalItems,
                isSubscribing: _isSubscribing,
                creatorImageUrl: resolveCreatorImageUrl(topic.createdByImageUrl),
                creatorUsername: topic.createdByUsername,
                onSettings: _handleSettingsTap,
                onFollowUnfollow: _handleFollowUnfollow,
                onRemoveSharedTopic: removeSharedTopicCallback(
                  topic: topic,
                  onRemoveSharedTopic: _handleRemoveSharedTopic,
                  currentUserId: widget.currentUser.id,
                ),
                onCreatorTap: () => openTopicCreatorProfile(
                  context: context,
                  currentTopic: _currentTopic,
                  currentUser: widget.currentUser,
                ),
                onExport: _handleExportTopicDeck,
                hideTitleCount: false,
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              Flexible(
                child: TopicDrawerContent(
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
                  canEditCardsInTopic: topic.userShareStatus != 'pending' &&
                      (topic.userTopicOwner == true ||
                          topic.createdByUserId == widget.currentUser.id),
                  showShareRequestActions: topic.userShareStatus == 'pending',
                  shareRequestIsCoOwner: topic.userTopicOwner == true,
                  isHandlingShareRequest: _isHandlingShareRequest,
                  onAcceptShareRequest: _handleAcceptShareRequest,
                  onDeclineShareRequest: _handleDeclineShareRequest,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Helper function to show topic drawer
void showTopicDrawer({
  required BuildContext context,
  required Topic topic,
  required User currentUser,
  ValueChanged<Topic>? onTopicUpdated,
  bool openSettingsOnOpen = false,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => TopicDrawer(
        topic: topic,
        currentUser: currentUser,
        onTopicUpdated: onTopicUpdated,
        scrollController: scrollController,
        openSettingsOnOpen: openSettingsOnOpen,
      ),
    ),
  );
}
