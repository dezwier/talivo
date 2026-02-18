import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart' show TopicService, topicIconAlreadyUsed, duplicateTopicIconErrorMessage;
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_share_drawer.dart'
    show showTopicShareDrawer;
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart'
    show showUserProfileDrawer;

class TopicDrawer extends StatefulWidget {
  final Topic topic;
  final User currentUser;
  final ValueChanged<Topic>? onTopicUpdated;
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when content is at top dismisses the sheet.
  final ScrollController? scrollController;

  const TopicDrawer({
    super.key,
    required this.topic,
    required this.currentUser,
    this.onTopicUpdated,
    this.scrollController,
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
  int _totalItems = 0; // Total count of items for this topic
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
  Topic? _currentTopic; // Track current topic (may be updated)

  @override
  void initState() {
    super.initState();
    _currentTopic = widget.topic;
    _setupLanguages();
    _loadDictionaryItems();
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
    final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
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

  Widget _buildCreatorAvatar(BuildContext context) {
    final username = _currentTopic?.createdByUsername;
    final imageUrl = _getCreatorImageUrl(_currentTopic?.createdByImageUrl);
    final avatar = SizedBox(
      width: 20,
      height: 20,
      child: CircleAvatar(
        radius: 10,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
        child: imageUrl != null
            ? null
            : Text(
                username != null && username.isNotEmpty
                    ? username[0].toUpperCase()
                    : '?',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
              ),
      ),
    );
    return GestureDetector(
      onTap: _onCreatorAvatarTap,
      behavior: HitTestBehavior.opaque,
      child: avatar,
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
    if (learningLang != null && learningLang.isNotEmpty && learningLang != nativeLang) {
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
      // For public topics, use the topic creator's user_id to see their concepts
      // plus any public concepts in the topic
      // For private topics, show only user's cards
      final userId = _currentTopic!.visibility == 'public' 
          ? _currentTopic!.createdByUserId  // Public topics: show topic creator's concepts + public ones
          : widget.currentUser.id;  // Private topics: show only user's concepts
      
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
            .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
            .toList();

      setState(() {
        if (loadMore) {
          _items.addAll(newItems);
          _currentPage++;
        } else {
          _items = newItems;
          _currentPage = 1;
          _totalItems = result['total'] as int? ?? 0;
        }
        _hasNextPage = result['has_next'] as bool? ?? false;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Error loading dictionary items: ${e.toString()}';
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh the dictionary items to get updated item
    await _loadDictionaryItems();
  }

  Future<void> _handleEdit(PairedDictionaryItem item, void Function()? onEditDoneWithoutRegen) async {
    final result = await showEditConceptDrawer(context, item);

    if (result?.success != true || !mounted) return;
    if (result!.phraseChanged) {
      if (mounted) {
        AppSnackbar.showSuccessShort(context, 'You\'ll be notified when the card is updated.');
      }
      final store = Provider.of<TaskNotificationStore>(context, listen: false);
      final processingStore = Provider.of<CardProcessingStore>(context, listen: false);
      Navigator.of(context).pop(); // close drawer immediately
      processingStore.addEditInProgress(item.conceptId);
      final notificationTitle = AppLocalizations.of(context)!.notificationCardUpdated;
      runPostEditRegenAndAudio(item).then((_) {
        store.addCompleted(
          HeavyTaskType.cardEdited,
          title: notificationTitle,
          payload: {'conceptId': item.conceptId, 'conceptTerm': item.conceptTerm ?? ''},
        );
        if (mounted) _loadDictionaryItems();
      }).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
      });
    } else {
      onEditDoneWithoutRegen?.call();
      if (mounted) {
        AppSnackbar.showSuccessShort(context, 'Changes saved.');
      }
    }
  }

  void _showConceptDrawerForItem(PairedDictionaryItem item) {
    showConceptDrawer(
      context,
      conceptId: item.conceptId,
      languageVisibility: _languageVisibility,
      languagesToShow: _languagesToShow,
      targetLanguageCode: widget.currentUser.langLearning,
      onEdit: (_, onEditDoneWithoutRegen) => _handleEdit(item, onEditDoneWithoutRegen),
      onDelete: (_) => _handleDelete(item),
      onItemUpdated: () => _handleItemUpdated(item),
      userId: widget.currentUser.id,
    );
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
          Navigator.of(context).pop(); // Close concept drawer
          AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.topicsTranslationDeletedSuccess);
        }
      } catch (e) {
        if (mounted) {
          AppSnackbar.showError(context, '${AppLocalizations.of(context)!.topicsTranslationDeleteFailed}: ${e.toString()}');
        }
      }
    }
  }

  void _handleShareTap() {
    showTopicShareDrawer(
      context: context,
      topic: _currentTopic!,
      currentUser: widget.currentUser,
      onTopicUpdated: (updated) {
        setState(() => _currentTopic = updated);
        widget.onTopicUpdated?.call(updated);
      },
    );
  }

  void _handleSettingsTap() {
    _editTitleController.text = _currentTopic!.name;
    _editDescriptionController.text = _currentTopic!.description ?? '';
    _editIconController.text = _currentTopic!.icon ?? '';
    _editVisibility = _currentTopic!.visibility;

    // Notifier so sheet content rebuilds immediately when visibility toggles (save is async).
    final visibilityNotifier = ValueNotifier<String?>(_editVisibility);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final bottomInset = MediaQuery.of(sheetContext).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.9,
            ),
            decoration: BoxDecoration(
              color: Theme.of(sheetContext).brightness == Brightness.dark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: ValueListenableBuilder<String?>(
              valueListenable: visibilityNotifier,
              builder: (_, visibilityValue, __) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Row(
                        children: [
                          Text(
                            AppLocalizations.of(context)!.topicsEditTopicIslandTitle,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.of(sheetContext).pop(),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _editTitleController,
                                builder: (context, value, _) {
                                  const maxTitle = 100;
                                  final len = value.text.length;
                                  return TextField(
                                    controller: _editTitleController,
                                    textInputAction: TextInputAction.done,
                                    maxLength: maxTitle,
                                    decoration: InputDecoration(
                                      labelText: AppLocalizations.of(context)!.topicsTopicTitleLabel,
                                      hintText: AppLocalizations.of(context)!.topicsTopicTitleHint,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 14),
                                      counterText: len >= maxTitle ? '$len / $maxTitle' : '',
                                    ),
                                    textCapitalization: TextCapitalization.none,
                                  );
                                },
                              ),
                              const SizedBox(height: 12),
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _editIconController,
                                builder: (context, value, _) {
                                  const maxIcon = 1;
                                  final len = value.text.length;
                                  return TextField(
                                    controller: _editIconController,
                                    textInputAction: TextInputAction.done,
                                    maxLength: maxIcon,
                                    decoration: InputDecoration(
                                      labelText: AppLocalizations.of(context)!.topicsTopicIconLabel,
                                      hintText: AppLocalizations.of(context)!.topicsTopicIconHint,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 14),
                                      counterText: len >= maxIcon ? '$len / $maxIcon' : '',
                                    ),
                                    textCapitalization: TextCapitalization.none,
                                  );
                                },
                              ),
                              const SizedBox(height: 12),
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: _editDescriptionController,
                                builder: (context, value, _) {
                                  const maxDescription = 300;
                                  final len = value.text.length;
                                  return TextField(
                                    controller: _editDescriptionController,
                                    textInputAction: TextInputAction.done,
                                    maxLength: maxDescription,
                                    decoration: InputDecoration(
                                      labelText: AppLocalizations.of(context)!.topicsTopicDescriptionLabel,
                                      hintText: AppLocalizations.of(context)!.topicsTopicDescriptionHint,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 16, vertical: 14),
                                      counterText: len >= maxDescription ? '$len / $maxDescription' : '',
                                    ),
                                    textCapitalization: TextCapitalization.none,
                                    minLines: 2,
                                    maxLines: 4,
                                  );
                                },
                              ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              value: visibilityValue ?? _editVisibility,
                              decoration: InputDecoration(
                                labelText: AppLocalizations.of(context)!.dictionaryVisibilityLabel,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: 'private',
                                  child: Text(AppLocalizations.of(context)!.topicsPrivateLabel),
                                ),
                                DropdownMenuItem(
                                  value: 'public',
                                  child: Text(AppLocalizations.of(context)!.topicsPublicLabel),
                                ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;
                                _editVisibility = value;
                                visibilityNotifier.value = value;
                              },
                            ),
                            const SizedBox(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                  onPressed: (_isUpdating || _isDeleting)
                                      ? null
                                      : () => _handleDeleteTopic(sheetContext),
                                  style: TextButton.styleFrom(
                                    foregroundColor:
                                        Theme.of(context).colorScheme.error,
                                  ),
                                  child: _isDeleting
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : Text(AppLocalizations.of(context)!.topicsDeleteTopicButton),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TextButton(
                                      onPressed: (_isUpdating || _isDeleting)
                                          ? null
                                          : () => Navigator.of(sheetContext).pop(),
                                      child: Text(AppLocalizations.of(context)!.commonCancelButton),
                                    ),
                                    const SizedBox(width: 8),
                                    ElevatedButton(
                                      onPressed: (_isUpdating || _isDeleting)
                                          ? null
                                          : () => _saveSettingsSheet(sheetContext, visibilityNotifier),
                                      child: _isUpdating
                                          ? const SizedBox(
                                              height: 20,
                                              width: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                              ),
                                            )
                                          : Text(AppLocalizations.of(context)!.commonSaveButton),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// Called when Save is tapped in the settings sheet. May show visibility
  /// confirmation dialog, then updates topic and pops the sheet.
  Future<void> _saveSettingsSheet(
    BuildContext sheetContext,
    ValueNotifier<String?> visibilityNotifier,
  ) async {
    final newVisibility = visibilityNotifier.value ?? _editVisibility;
    final currentVisibility = _currentTopic?.visibility;
    final sharedCount = _currentTopic?.sharedCount ?? 0;
    final subscribedCount = _currentTopic?.subscribedCount ?? 0;

    bool proceed = true;
    if (newVisibility == 'public' &&
        currentVisibility == 'private' &&
        sharedCount > 0) {
      proceed = await showDialog<bool>(
        context: sheetContext,
        builder: (ctx) {
          final l10n = AppLocalizations.of(ctx)!;
          return AlertDialog(
            title: Text(l10n.topicsMakeTopicPublicTitle),
            content: Text(l10n.topicsMakeTopicPublicMessage(sharedCount.toString())),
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
      ) ?? false;
    } else if (newVisibility == 'private' &&
        currentVisibility == 'public' &&
        subscribedCount > 0) {
      proceed = await showDialog<bool>(
        context: sheetContext,
        builder: (ctx) {
          final l10n = AppLocalizations.of(ctx)!;
          return AlertDialog(
            title: Text(l10n.topicsMakeTopicPrivateTitle),
            content: Text(l10n.topicsMakeTopicPrivateMessage(subscribedCount.toString())),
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
      ) ?? false;
    }

    if (!proceed || !mounted) return;
    _editVisibility = newVisibility;
    await _handleUpdateTopic(sheetContext, popOnSuccess: true);
  }

  Future<void> _handleDeleteTopic(BuildContext dialogContext) async {
    // Confirm deletion
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.topicsDeleteTopicConfirmTitle),
          content: Text(l10n.topicsDeleteTopicConfirmMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.commonCancelButton),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(l10n.commonDeleteButton),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    if (_currentTopic == null) {
      return;
    }

    setState(() {
      _isDeleting = true;
    });

    final result = await TopicService.deleteTopic(_currentTopic!.id);

    setState(() {
      _isDeleting = false;
    });

    if (result['success'] == true) {
      // Refresh topics provider
      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();
      
      // Close both dialogs and the drawer
      Navigator.of(dialogContext).pop();
      if (mounted) {
        Navigator.of(context).pop();
      }
      
      if (mounted) {
        AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.topicsTopicDeletedSuccess);
      }
    } else {
      final errorMessage = result['error'] as String? ?? AppLocalizations.of(context)!.topicsTopicDeleteFailed;
      AppSnackbar.showError(context, errorMessage);
    }
  }

  Future<void> _handleUpdateTopic(BuildContext dialogContext,
      {bool popOnSuccess = true}) async {
    final title = _editTitleController.text.trim();
    if (title.isEmpty) {
      AppSnackbar.showError(context, AppLocalizations.of(context)!.commonPleaseEnterTitle);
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

    final result = await TopicService.updateTopic(
      _currentTopic!.id,
      name: title,
      description: _editDescriptionController.text.trim().isNotEmpty
          ? _editDescriptionController.text.trim()
          : null,
      icon: iconTrimmed.isNotEmpty ? iconTrimmed : null,
      visibility: _editVisibility,
    );

    setState(() {
      _isUpdating = false;
    });

    if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      setState(() {
        _currentTopic = updatedTopic;
        // Keep edit field in sync with server response (preserve title case from API)
        _editTitleController.text = updatedTopic.name;
      });

      // Refresh topics provider
      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();

      if (popOnSuccess) {
        Navigator.of(dialogContext).pop();
      }
      widget.onTopicUpdated?.call(updatedTopic);

      AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.topicsTopicUpdatedSuccess);
    } else {
      final errorMessage = result['error'] as String? ?? AppLocalizations.of(context)!.topicsTopicUpdateFailed;
      AppSnackbar.showError(context, errorMessage);
    }
  }

  Future<void> _handleFollowUnfollow() async {
    if (_currentTopic == null) return;
    setState(() => _isSubscribing = true);
    try {
      final result = await TopicService.subscribeTopic(_currentTopic!.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        setState(() {
          _currentTopic = updatedTopic;
          _isSubscribing = false;
        });
        widget.onTopicUpdated?.call(updatedTopic);
      } else {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(context, result['error'] as String? ?? AppLocalizations.of(context)!.topicsFollowUpdateFailed);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubscribing = false);
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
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
          // Handle bar
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon, title + count, avatar, globe/lock + count, share/cog or follow on right
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      _currentTopic!.icon ?? '📚',
                      style: const TextStyle(fontSize: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              _currentTopic!.name,
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _totalItems.toString(),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.5),
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildCreatorAvatar(context),
                    const SizedBox(width: 8),
                    Icon(
                      _currentTopic!.visibility == 'public'
                          ? (_currentTopic!.userSubscribed == true ||
                                    _currentTopic!.createdByUserId == widget.currentUser.id
                                ? Icons.people
                                : Icons.people_outline)
                          : Icons.lock,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _currentTopic!.visibility == 'public'
                          ? _currentTopic!.subscribedCount.toString()
                          : _currentTopic!.sharedCount.toString(),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontSize: 12,
                          ),
                    ),
                    if (_currentTopic!.createdByUserId == widget.currentUser.id) ...[
                      const SizedBox(width: 12),
                      if (_currentTopic!.visibility == 'private') ...[
                        IconButton(
                          icon: const Icon(Icons.share, size: 18),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: _handleShareTap,
                          tooltip: AppLocalizations.of(context)!.topicsShareTopicTooltip,
                        ),
                      ],
                      IconButton(
                        icon: const Icon(Icons.settings, size: 18),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: _handleSettingsTap,
                        tooltip: AppLocalizations.of(context)!.topicsTopicSettingsTooltip,
                      ),
                    ] else if (_currentTopic!.visibility == 'public') ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _isSubscribing ? null : _handleFollowUnfollow,
                        child: Text(
                          _currentTopic!.userSubscribed == true
                              ? AppLocalizations.of(context)!.topicsUnfollowLabel
                              : AppLocalizations.of(context)!.topicsFollowLabel,
                        ),
                      ),
                    ],
                  ],
                ),
                // Description below both (icon and title), aligned to the left
                if (_currentTopic!.description != null && _currentTopic!.description!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _currentTopic!.description!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                        ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          // Content
          Flexible(
            child: _buildContent(),
          ),
        ],
      ),
        );
      },
    );
  }

  Widget _buildContent() {
    if (_isLoading && _items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_errorMessage != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                AppLocalizations.of(context)!.topicsErrorLoadingItems,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => _loadDictionaryItems(),
                child: Text(AppLocalizations.of(context)!.commonRetry),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 16),
              Text(
                AppLocalizations.of(context)!.topicsNoItemsInTopic,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                AppLocalizations.of(context)!.topicsAddPhrasesToTopicHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: widget.scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      itemCount: _items.length + (_hasNextPage ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          // Loading more indicator
          if (_isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            );
          }
          // Load more trigger
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _loadDictionaryItems(loadMore: true);
          });
          return const SizedBox.shrink();
        }

        final item = _items[index];
        return DictionaryItemWidget(
          item: item,
          sourceLanguageCode: widget.currentUser.langNative,
          targetLanguageCode: widget.currentUser.langLearning,
          languageVisibility: _languageVisibility,
          languagesToShow: _languagesToShow,
          showDescription: true,
          showExtraInfo: true,
          showImage: true,
          showConceptInfo: true,
          showActionButtons: true,
          allItems: _items,
          onTap: () => _showConceptDrawerForItem(item),
          onEdit: () => _handleEdit(item, null),
          onDelete: () => _handleDelete(item),
          onItemUpdated: (updatedItem) => _handleItemUpdated(updatedItem),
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
      ),
    ),
  );
}
