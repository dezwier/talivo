import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart'
    show TopicService, topicIconAlreadyUsed, duplicateTopicIconErrorMessage;
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_share_drawer.dart'
    show TopicShareContent;
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart'
    show showUserProfileDrawer;
import 'package:archipelago/src/features/profile/presentation/widgets/topic_edit_sheet.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer_header.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_island_remove_confirm_dialog.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer_content.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/export_flashcards_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';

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
  Map<String, bool> _languageVisibility = {};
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

  String? _getCreatorImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('file://')) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl =
        imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  /// Minus / leave-shared: non–first-owner recipients (viewer or co-owner) with an accepted share.
  VoidCallback? _removeSharedTopicCallback(Topic t) {
    if (t.visibility != 'private' || t.userShared != true) return null;
    if (t.userIsFirstTopicOwner == true) return null;
    if (t.userIsFirstTopicOwner == false) return _handleRemoveSharedTopic;
    return t.createdByUserId != widget.currentUser.id
        ? _handleRemoveSharedTopic
        : null;
  }

  void _onCreatorAvatarTap() {
    // Use creator from topic (same as leaderboard: user comes with the list/detail response)
    final creatorUser = _currentTopic?.createdByUser;
    if (creatorUser != null) {
      showUserProfileDrawer(
        context: context,
        viewedUser: creatorUser,
        currentUser: widget.currentUser,
      );
      return;
    }
    // Fallback: if topic is ours, open own profile
    if (_currentTopic?.createdByUserId == widget.currentUser.id) {
      showUserProfileDrawer(
        context: context,
        viewedUser: widget.currentUser,
        currentUser: widget.currentUser,
      );
      return;
    }
    AppSnackbar.showError(
      context,
      AppLocalizations.of(context)!.profileErrorCheckingUsername,
    );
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

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh the dictionary items to get updated item
    await _loadDictionaryItems();
  }

  Future<void> _handleEdit(PairedDictionaryItem item,
      void Function()? onEditDoneWithoutRegen) async {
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
    if (savedResult.hadLemmaMutations) {
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      processingStore.addEditInProgress(item.conceptId);
      runEditGenerationInBackground(
        result: savedResult,
        conceptId: item.conceptId,
        userId: item.userId,
      ).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
        if (mounted) {
          Provider.of<UserNotificationStore>(context, listen: false)
              .refreshInBackground(authenticatedUserId: widget.currentUser.id);
          _loadDictionaryItems();
        }
      });
    } else {
      _loadDictionaryItems();
    }
  }

  Future<void> _handleDelete(PairedDictionaryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );

    if (confirmed == true && mounted) {
      try {
        // Delete the item by calling the API
        await DictionaryService.instance.deleteConcept(
          conceptId: item.conceptId,
        );

        // Refresh the dictionary items
        await _loadDictionaryItems();

        if (mounted) {
          final navigator = Navigator.of(context);
          // Close edit + concept drawers when delete originated from edit.
          await navigator.maybePop();
          await navigator.maybePop();
          AppSnackbar.showSuccess(context,
              AppLocalizations.of(context)!.topicsTranslationDeletedSuccess);
        }
      } catch (e) {
        if (mounted) {
          AppSnackbar.showError(context,
              '${AppLocalizations.of(context)!.topicsTranslationDeleteFailed}: ${e.toString()}');
        }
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
        _removeSharedTopicCallback(topic) != null &&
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
    if (topic.createdByUserId == widget.currentUser.id)
      return widget.currentUser;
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
    final imageUrl = _getCreatorImageUrl(topic.createdByImageUrl) ??
        _getCreatorImageUrl(creator.imageUrl);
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

  void _handleSettingsTap() {
    _editTitleController.text = _currentTopic!.name;
    _editDescriptionController.text = _currentTopic!.description ?? '';
    _editIconController.text = _currentTopic!.icon ?? '';
    _editVisibility = _currentTopic!.visibility;
    final canUnsubscribeTopic = (_currentTopic!.visibility == 'private' &&
            _currentTopic!.userShared == true) ||
        (_currentTopic!.visibility == 'public' &&
            _currentTopic!.userSubscribed == true);
    final useUnfollowCopyForUnsubscribe = _currentTopic!.visibility == 'public' &&
        _currentTopic!.userSubscribed == true;
    final canEditTopic = _canEditTopic(_currentTopic!);
    final canShareTopic = _canShareTopic(_currentTopic!);
    final visibilityNotifier = ValueNotifier<String?>(_editVisibility);
    if (widget.openSettingsOnOpen) {
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => TopicEditSheet(
          titleController: _editTitleController,
          descriptionController: _editDescriptionController,
          iconController: _editIconController,
          initialVisibility: _editVisibility,
          visibilityNotifier: visibilityNotifier,
          isUpdating: _isUpdating,
          isDeleting: _isDeleting,
          onSave: (ctx, newVisibility) =>
              _saveSettingsSheet(ctx, newVisibility),
          onDelete: _handleDeleteTopic,
          onClose: () => Navigator.of(sheetContext).pop(),
          canSetPublic: widget.currentUser.isAdmin,
          canEditTopic: canEditTopic,
          canShareTopic: canShareTopic,
          canUnsubscribeTopic: canUnsubscribeTopic,
          useUnfollowCopyForUnsubscribe: useUnfollowCopyForUnsubscribe,
          isUnsubscribing: _isSubscribing,
          onUnsubscribe:
              canUnsubscribeTopic ? _handleUnsubscribeFromSettings : null,
          topicName: _currentTopic!.name,
          topicIcon: _currentTopic!.icon,
          topicTypeLabel: _settingsTopicTypeLabel(_currentTopic!),
          topicTypeLeading: _settingsTopicTypeLeading(_currentTopic!),
          shareSection: canShareTopic
              ? TopicShareContent(
                  topic: _currentTopic!,
                  currentUser: widget.currentUser,
                  onTopicUpdated: (updated) {
                    setState(() => _currentTopic = updated);
                    widget.onTopicUpdated?.call(updated);
                  },
                )
              : null,
        ),
      );
      // Close the topic-drawer host so only the settings drawer remains visible.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).pop();
        }
      });
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => TopicEditSheet(
        titleController: _editTitleController,
        descriptionController: _editDescriptionController,
        iconController: _editIconController,
        initialVisibility: _editVisibility,
        visibilityNotifier: visibilityNotifier,
        isUpdating: _isUpdating,
        isDeleting: _isDeleting,
        onSave: (ctx, newVisibility) => _saveSettingsSheet(ctx, newVisibility),
        onDelete: _handleDeleteTopic,
        onClose: () => Navigator.of(sheetContext).pop(),
        canSetPublic: widget.currentUser.isAdmin,
        canEditTopic: canEditTopic,
        canShareTopic: canShareTopic,
        canUnsubscribeTopic: canUnsubscribeTopic,
        useUnfollowCopyForUnsubscribe: useUnfollowCopyForUnsubscribe,
        isUnsubscribing: _isSubscribing,
        onUnsubscribe:
            canUnsubscribeTopic ? _handleUnsubscribeFromSettings : null,
        topicName: _currentTopic!.name,
        topicIcon: _currentTopic!.icon,
        topicTypeLabel: _settingsTopicTypeLabel(_currentTopic!),
        topicTypeLeading: _settingsTopicTypeLeading(_currentTopic!),
        shareSection: canShareTopic
            ? TopicShareContent(
                topic: _currentTopic!,
                currentUser: widget.currentUser,
                onTopicUpdated: (updated) {
                  setState(() => _currentTopic = updated);
                  widget.onTopicUpdated?.call(updated);
                },
              )
            : null,
      ),
    );
  }

  Future<void> _handleUnsubscribeFromSettings() async {
    if (_currentTopic == null) return;
    final topic = _currentTopic!;

    if (topic.visibility == 'private' && topic.userShared == true) {
      final ok = await showTopicIslandRemoveSharedConfirm(
        context,
        creatorDisplayName: _creatorDisplayNameForSharedConfirm(topic),
      );
      if (!ok || !mounted) return;
      setState(() => _isSubscribing = true);
      try {
        final result = await TopicService.leaveSharedTopic(topic.id);
        if (!mounted) return;
        if (result['success'] == true) {
          final updatedTopic = result['topic'] as Topic;
          final topicsProvider =
              Provider.of<TopicsProvider>(context, listen: false);
          await topicsProvider.refresh();
          if (!mounted) return;
          setState(() {
            _currentTopic = updatedTopic;
            _isSubscribing = false;
          });
          widget.onTopicUpdated?.call(updatedTopic);
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        } else {
          setState(() => _isSubscribing = false);
          AppSnackbar.showError(
            context,
            result['error'] as String? ??
                AppLocalizations.of(context)!.topicsFollowUpdateFailed,
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isSubscribing = false);
          AppSnackbar.showError(context, 'Error: ${e.toString()}');
        }
      }
      return;
    }

    if (topic.visibility == 'public' && topic.userSubscribed == true) {
      final ok = await showTopicIslandRemovePublicConfirm(context);
      if (!ok || !mounted) return;
      setState(() => _isSubscribing = true);
      try {
        final result = await TopicService.subscribeTopic(topic.id);
        if (!mounted) return;
        if (result['success'] == true) {
          final updatedTopic = result['topic'] as Topic;
          final topicsProvider =
              Provider.of<TopicsProvider>(context, listen: false);
          await topicsProvider.refresh();
          if (!mounted) return;
          setState(() {
            _currentTopic = updatedTopic;
            _isSubscribing = false;
          });
          widget.onTopicUpdated?.call(updatedTopic);
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        } else {
          setState(() => _isSubscribing = false);
          AppSnackbar.showError(
            context,
            result['error'] as String? ??
                AppLocalizations.of(context)!.topicsFollowUpdateFailed,
          );
        }
      } catch (e) {
        if (mounted) {
          setState(() => _isSubscribing = false);
          AppSnackbar.showError(context, 'Error: ${e.toString()}');
        }
      }
    }
  }

  /// Called when Save is tapped in the settings sheet. May show visibility
  /// confirmation dialog, then updates topic while keeping the sheet open.
  Future<void> _saveSettingsSheet(
    BuildContext sheetContext,
    String? newVisibility,
  ) async {
    final newVal = newVisibility ?? _editVisibility;
    final currentVisibility = _currentTopic?.visibility;
    final subscribedCount = _currentTopic?.subscribedCount ?? 0;

    bool proceed = true;
    if (newVal == 'public' && currentVisibility == 'private') {
      proceed = await showDialog<bool>(
            context: sheetContext,
            builder: (ctx) {
              final l10n = AppLocalizations.of(ctx)!;
              return AlertDialog(
                title: Text(l10n.topicsMakeTopicPublicTitle),
                content: Text(l10n.topicsMakeTopicPublicConfirmMessage),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: Text(l10n.commonCancelButton),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(l10n.commonContinueButton),
                  ),
                ],
              );
            },
          ) ??
          false;
    } else if (newVal == 'private' &&
        currentVisibility == 'public' &&
        subscribedCount > 0) {
      proceed = await showDialog<bool>(
            context: sheetContext,
            builder: (ctx) {
              final l10n = AppLocalizations.of(ctx)!;
              return AlertDialog(
                title: Text(l10n.topicsMakeTopicPrivateTitle),
                content: Text(l10n
                    .topicsMakeTopicPrivateMessage(subscribedCount.toString())),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    child: Text(l10n.commonCancelButton),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    child: Text(l10n.commonContinueButton),
                  ),
                ],
              );
            },
          ) ??
          false;
    }

    if (!proceed || !mounted) return;
    _editVisibility = newVal;
    await _handleUpdateTopic(
      sheetContext,
      popOnSuccess: false,
      subtleSuccessFeedback: true,
    );
  }

  Future<void> _handleDeleteTopic(BuildContext dialogContext) async {
    // Confirm deletion
    final dialogResult = await showDialog<_DeleteTopicDialogResult>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        var deleteCardsInTopic = false;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(l10n.topicsDeleteTopicConfirmTitle),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.topicsDeleteTopicConfirmMessage),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: deleteCardsInTopic,
                    onChanged: (value) {
                      setDialogState(() {
                        deleteCardsInTopic = value;
                      });
                    },
                    title: Text(l10n.topicsDeleteCardsInTopicQuestion),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(
                    const _DeleteTopicDialogResult(
                      confirmed: false,
                      deleteCardsInTopic: false,
                    ),
                  ),
                  child: Text(l10n.commonCancelButton),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(
                    _DeleteTopicDialogResult(
                      confirmed: true,
                      deleteCardsInTopic: deleteCardsInTopic,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  child: Text(l10n.commonDeleteButton),
                ),
              ],
            );
          },
        );
      },
    );

    if (dialogResult?.confirmed != true) {
      return;
    }
    if (dialogResult?.deleteCardsInTopic == true) {
      // Intentionally left as a no-op for now; card deletion is not wired yet.
    }

    if (_currentTopic == null) {
      return;
    }

    setState(() {
      _isDeleting = true;
    });

    final result = await TopicService.deleteTopic(
      _currentTopic!.id,
      deleteCardsInTopic: dialogResult?.deleteCardsInTopic == true,
    );

    setState(() {
      _isDeleting = false;
    });

    if (result['success'] == true) {
      // Refresh topics provider
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();

      // Close both dialogs and the drawer
      Navigator.of(dialogContext).pop();
      if (mounted) {
        Navigator.of(context).pop();
      }

      if (mounted) {
        AppSnackbar.showSuccess(
            context, AppLocalizations.of(context)!.topicsTopicDeletedSuccess);
      }
    } else {
      final errorMessage = result['error'] as String? ??
          AppLocalizations.of(context)!.topicsTopicDeleteFailed;
      AppSnackbar.showError(context, errorMessage);
    }
  }

  Future<void> _handleUpdateTopic(
    BuildContext dialogContext, {
    bool popOnSuccess = true,
    bool subtleSuccessFeedback = false,
  }) async {
    final title = _editTitleController.text.trim();
    if (title.isEmpty) {
      AppSnackbar.showError(
          context, AppLocalizations.of(context)!.commonPleaseEnterTitle);
      return;
    }

    if (_currentTopic == null) {
      return;
    }

    final iconTrimmed = _editIconController.text.trim();
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final ownTopics = topicsProvider.topics
        .where((t) => t.createdByUserId == widget.currentUser.id)
        .toList();
    if (iconTrimmed.isNotEmpty &&
        topicIconAlreadyUsed(ownTopics, iconTrimmed,
            excludeTopicId: _currentTopic!.id)) {
      AppSnackbar.showError(
          context, duplicateTopicIconErrorMessage(iconTrimmed));
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    try {
      final result = await TopicService.updateTopic(
        _currentTopic!.id,
        name: title,
        description: _editDescriptionController.text.trim().isNotEmpty
            ? _editDescriptionController.text.trim()
            : null,
        icon: iconTrimmed.isNotEmpty ? iconTrimmed : null,
        visibility: _editVisibility,
      );

      if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      setState(() {
        _currentTopic = updatedTopic;
        // Keep edit field in sync with server response (preserve title case from API)
        _editTitleController.text = updatedTopic.name;
      });

      // Refresh topics provider
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();

      if (popOnSuccess) {
        Navigator.of(dialogContext).pop();
      }
      widget.onTopicUpdated?.call(updatedTopic);

        if (subtleSuccessFeedback) {
          AppSnackbar.showSuccessShort(
            context,
            AppLocalizations.of(context)!.topicsTopicUpdatedSuccess,
          );
        } else {
          AppSnackbar.showSuccess(
            context,
            AppLocalizations.of(context)!.topicsTopicUpdatedSuccess,
          );
        }
      } else {
        final errorMessage = result['error'] as String? ??
            AppLocalizations.of(context)!.topicsTopicUpdateFailed;
        AppSnackbar.showError(context, errorMessage);
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        toFriendlyNetworkMessage(
          e,
          fallback: AppLocalizations.of(context)!.topicsTopicUpdateFailed,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isUpdating = false;
        });
      }
    }
  }

  Future<void> _handleFollowUnfollow() async {
    if (_currentTopic == null) return;
    if (_currentTopic!.userSubscribed == true) {
      final ok = await showTopicIslandRemovePublicConfirm(context);
      if (!ok || !mounted) return;
    }
    setState(() => _isSubscribing = true);
    try {
      final result = await TopicService.subscribeTopic(_currentTopic!.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        setState(() {
          _currentTopic = updatedTopic;
          _isSubscribing = false;
        });
        widget.onTopicUpdated?.call(updatedTopic);
      } else {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(
            context,
            result['error'] as String? ??
                AppLocalizations.of(context)!.topicsFollowUpdateFailed);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
    }
  }

  String _creatorDisplayNameForSharedConfirm(Topic topic) {
    final u = topic.createdByUser;
    if (u?.fullName != null && u!.fullName!.trim().isNotEmpty) {
      return u.fullName!.trim();
    }
    return topic.createdByUsername ?? '?';
  }

  Future<void> _handleRemoveSharedTopic() async {
    if (_currentTopic == null) return;
    final ok = await showTopicIslandRemoveSharedConfirm(
      context,
      creatorDisplayName: _creatorDisplayNameForSharedConfirm(_currentTopic!),
    );
    if (!ok || !mounted) return;
    setState(() => _isSubscribing = true);
    try {
      final result = await TopicService.leaveSharedTopic(_currentTopic!.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        setState(() {
          _currentTopic = updatedTopic;
          _isSubscribing = false;
        });
        widget.onTopicUpdated?.call(updatedTopic);
        if (mounted) Navigator.of(context).pop();
      } else {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(
          context,
          result['error'] as String? ??
              AppLocalizations.of(context)!.topicsFollowUpdateFailed,
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
    }
  }

  Future<void> _handleAcceptShareRequest() async {
    if (_currentTopic == null) return;
    setState(() => _isHandlingShareRequest = true);
    final result = await TopicService.acceptShareRequest(_currentTopic!.id);
    if (!mounted) return;
    setState(() => _isHandlingShareRequest = false);
    if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      setState(() => _currentTopic = updatedTopic);
      widget.onTopicUpdated?.call(updatedTopic);
      AppSnackbar.showSuccess(context, 'Sharing request accepted');
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();
      if (!mounted) return;
      Provider.of<UserCardsDataRefreshNotifier>(context, listen: false)
          .request();
      // Keep current drawer cards static; only update header/actions state.
    } else {
      AppSnackbar.showError(
          context, result['error'] as String? ?? 'Failed to accept request');
    }
  }

  Future<void> _handleDeclineShareRequest() async {
    if (_currentTopic == null) return;
    setState(() => _isHandlingShareRequest = true);
    final result = await TopicService.declineShareRequest(_currentTopic!.id);
    if (!mounted) return;
    setState(() => _isHandlingShareRequest = false);
    if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      setState(() => _currentTopic = updatedTopic);
      widget.onTopicUpdated?.call(updatedTopic);
      AppSnackbar.showSuccess(context, 'Sharing request declined');
      if (mounted) Navigator.of(context).pop();
    } else {
      AppSnackbar.showError(
          context, result['error'] as String? ?? 'Failed to decline request');
    }
  }

  int _resolvedDictionaryUserId(Topic topic) {
    final isPendingSharePreview =
        topic.visibility == 'private' && topic.userShareStatus == 'pending';
    return (topic.visibility == 'public' || isPendingSharePreview)
        ? topic.createdByUserId
        : widget.currentUser.id;
  }

  Future<List<int>> _fetchConceptIdsForTopicExport() async {
    final topic = _currentTopic;
    if (topic == null) return const <int>[];
    final Set<int> conceptIdSet = {};
    int currentPage = 1;
    bool hasMorePages = true;
    final userId = _resolvedDictionaryUserId(topic);
    while (hasMorePages) {
      final result = await DictionaryService.instance.getDictionary(
        userId: userId,
        page: currentPage,
        pageSize: 100,
        sortBy: 'alphabetical',
        visibleLanguageCodes: _languagesToShow,
        topicIds: [topic.id],
        includeWithoutTopic: false,
      );
      final List<dynamic>? itemsData = result['items'] as List<dynamic>?;
      if (itemsData == null) break;
      for (final item in itemsData) {
        final conceptId = (item as Map<String, dynamic>)['concept_id'] as int?;
        if (conceptId != null) conceptIdSet.add(conceptId);
      }
      hasMorePages = result['has_next'] as bool? ?? false;
      currentPage++;
    }
    return conceptIdSet.toList();
  }

  void _handleExportTopicDeck() {
    final topic = _currentTopic;
    if (topic == null) return;
    final allLanguages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    showExportFlashcardsDrawer(
      context: context,
      fetchConceptIds: _fetchConceptIdsForTopicExport,
      nativeLanguageCode: widget.currentUser.langNative,
      learningLanguageCode: widget.currentUser.langLearning,
      allLanguages: allLanguages,
      isSubscriber: widget.currentUser.isSubscriber,
      onOpenPremiumDrawer: () {
        if (!mounted) return;
        showPremiumComparisonDrawer(context);
      },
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
                creatorImageUrl: _getCreatorImageUrl(topic.createdByImageUrl),
                creatorUsername: topic.createdByUsername,
                onSettings: _handleSettingsTap,
                onFollowUnfollow: _handleFollowUnfollow,
                onRemoveSharedTopic: _removeSharedTopicCallback(topic),
                onCreatorTap: _onCreatorAvatarTap,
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
                  onRefreshConcept: (_) async {
                    await _loadDictionaryItems();
                  },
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
