part of 'profile_topic_drawer.dart';

extension _TopicDrawerActions on _TopicDrawerState {
  void _handleSettingsTap() {
    _editTitleController.text = _currentTopic!.name;
    _editDescriptionController.text = _currentTopic!.description ?? '';
    _editIconController.text = _currentTopic!.icon ?? '';
    _editVisibility = _currentTopic!.visibility;
    final canUnsubscribeTopic = (_currentTopic!.visibility == 'private' &&
            _currentTopic!.userShared == true) ||
        (_currentTopic!.visibility == 'public' &&
            _currentTopic!.userSubscribed == true);
    final useUnfollowCopyForUnsubscribe =
        _currentTopic!.visibility == 'public' &&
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
                    _mutateState(() => _currentTopic = updated);
                    widget.onTopicUpdated?.call(updated);
                  },
                )
              : null,
        ),
      );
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
                  _mutateState(() => _currentTopic = updated);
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
      _mutateState(() => _isSubscribing = true);
      try {
        final result = await TopicService.leaveSharedTopic(topic.id);
        if (!mounted) return;
        if (result['success'] == true) {
          final updatedTopic = result['topic'] as Topic;
          final topicsProvider =
              Provider.of<TopicsProvider>(context, listen: false);
          await topicsProvider.refresh();
          if (!mounted) return;
          _mutateState(() {
            _currentTopic = updatedTopic;
            _isSubscribing = false;
          });
          widget.onTopicUpdated?.call(updatedTopic);
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        } else {
          _mutateState(() => _isSubscribing = false);
          AppSnackbar.showError(
            context,
            result['error'] as String? ??
                AppLocalizations.of(context)!.topicsFollowUpdateFailed,
          );
        }
      } catch (e) {
        if (mounted) {
          _mutateState(() => _isSubscribing = false);
          AppSnackbar.showError(context, 'Error: ${e.toString()}');
        }
      }
      return;
    }

    if (topic.visibility == 'public' && topic.userSubscribed == true) {
      final ok = await showTopicIslandRemovePublicConfirm(context);
      if (!ok || !mounted) return;
      _mutateState(() => _isSubscribing = true);
      try {
        final result = await TopicService.subscribeTopic(topic.id);
        if (!mounted) return;
        if (result['success'] == true) {
          final updatedTopic = result['topic'] as Topic;
          final topicsProvider =
              Provider.of<TopicsProvider>(context, listen: false);
          await topicsProvider.refresh();
          if (!mounted) return;
          _mutateState(() {
            _currentTopic = updatedTopic;
            _isSubscribing = false;
          });
          widget.onTopicUpdated?.call(updatedTopic);
          if (mounted && Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
          }
        } else {
          _mutateState(() => _isSubscribing = false);
          AppSnackbar.showError(
            context,
            result['error'] as String? ??
                AppLocalizations.of(context)!.topicsFollowUpdateFailed,
          );
        }
      } catch (e) {
        if (mounted) {
          _mutateState(() => _isSubscribing = false);
          AppSnackbar.showError(context, 'Error: ${e.toString()}');
        }
      }
    }
  }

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
                content:
                    Text(l10n.topicsMakeTopicPrivateMessage(subscribedCount)),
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

    if (!proceed || !mounted || !sheetContext.mounted) return;
    _editVisibility = newVal;
    await _handleUpdateTopic(
      sheetContext,
      popOnSuccess: false,
      subtleSuccessFeedback: true,
    );
  }

  Future<void> _handleDeleteTopic(BuildContext dialogContext) async {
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
    if (dialogResult?.deleteCardsInTopic == true) {}

    if (_currentTopic == null) {
      return;
    }

    _mutateState(() {
      _isDeleting = true;
    });

    final result = await TopicService.deleteTopic(
      _currentTopic!.id,
      deleteCardsInTopic: dialogResult?.deleteCardsInTopic == true,
    );

    _mutateState(() {
      _isDeleting = false;
    });

    if (result['success'] == true) {
      if (!mounted) return;
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();

      if (!dialogContext.mounted) return;
      Navigator.of(dialogContext).pop();
      if (!mounted) return;
      Navigator.of(context).pop();

      if (!mounted) return;
      AppSnackbar.showSuccess(
          context, AppLocalizations.of(context)!.topicsTopicDeletedSuccess);
    } else {
      if (!mounted) return;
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

    _mutateState(() {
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
        _mutateState(() {
          _currentTopic = updatedTopic;
          _editTitleController.text = updatedTopic.name;
        });

        if (!mounted) return;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();

        if (popOnSuccess) {
          if (!dialogContext.mounted) return;
          Navigator.of(dialogContext).pop();
        }
        widget.onTopicUpdated?.call(updatedTopic);

        if (!mounted) return;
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
        if (!mounted) return;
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
        _mutateState(() {
          _isUpdating = false;
        });
      }
    }
  }

  Future<void> _handleFollowUnfollow() async {
    if (_currentTopic == null) return;
    // A premium pack: following it is what Premium unlocks.
    if (_currentTopic!.locked && _currentTopic!.userSubscribed != true) {
      showPremiumComparisonDrawer(context);
      return;
    }
    if (_currentTopic!.userSubscribed == true) {
      final ok = await showTopicIslandRemovePublicConfirm(context);
      if (!ok || !mounted) return;
    }
    _mutateState(() => _isSubscribing = true);
    try {
      final result = await TopicService.subscribeTopic(_currentTopic!.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        final lang = widget.currentUser.langLearning;
        if (updatedTopic.userSubscribed == true && lang != null) {
          await selectFollowedDeckInSavedFilters(
            userId: widget.currentUser.id,
            learningLanguageCode: lang,
            topicId: updatedTopic.id,
          );
        }
        await topicsProvider.refresh();
        if (!mounted) return;
        _mutateState(() {
          _currentTopic = updatedTopic;
          _isSubscribing = false;
        });
        widget.onTopicUpdated?.call(updatedTopic);
      } else if (result['error'] == 'premium_required') {
        // The app thought the pack was free (an old list): the backend decides.
        _mutateState(() => _isSubscribing = false);
        showPremiumComparisonDrawer(context);
      } else {
        _mutateState(() => _isSubscribing = false);
        AppSnackbar.showError(
            context,
            result['error'] as String? ??
                AppLocalizations.of(context)!.topicsFollowUpdateFailed);
      }
    } catch (e) {
      if (mounted) {
        _mutateState(() => _isSubscribing = false);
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
    _mutateState(() => _isSubscribing = true);
    try {
      final result = await TopicService.leaveSharedTopic(_currentTopic!.id);
      if (!mounted) return;
      if (result['success'] == true) {
        final updatedTopic = result['topic'] as Topic;
        final topicsProvider =
            Provider.of<TopicsProvider>(context, listen: false);
        await topicsProvider.refresh();
        if (!mounted) return;
        _mutateState(() {
          _currentTopic = updatedTopic;
          _isSubscribing = false;
        });
        widget.onTopicUpdated?.call(updatedTopic);
        if (mounted) Navigator.of(context).pop();
      } else {
        _mutateState(() => _isSubscribing = false);
        AppSnackbar.showError(
          context,
          result['error'] as String? ??
              AppLocalizations.of(context)!.topicsFollowUpdateFailed,
        );
      }
    } catch (e) {
      if (mounted) {
        _mutateState(() => _isSubscribing = false);
        AppSnackbar.showError(context, 'Error: ${e.toString()}');
      }
    }
  }

  Future<void> _handleAcceptShareRequest() async {
    if (_currentTopic == null) return;
    _mutateState(() => _isHandlingShareRequest = true);
    final result = await TopicService.acceptShareRequest(_currentTopic!.id);
    if (!mounted) return;
    _mutateState(() => _isHandlingShareRequest = false);
    if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      _mutateState(() => _currentTopic = updatedTopic);
      widget.onTopicUpdated?.call(updatedTopic);
      AppSnackbar.showSuccess(context, 'Sharing request accepted');
      final topicsProvider =
          Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();
      if (!mounted) return;
      Provider.of<UserCardsDataRefreshNotifier>(context, listen: false)
          .request(userId: widget.currentUser.id);
    } else {
      AppSnackbar.showError(
          context, result['error'] as String? ?? 'Failed to accept request');
    }
  }

  Future<void> _handleDeclineShareRequest() async {
    if (_currentTopic == null) return;
    _mutateState(() => _isHandlingShareRequest = true);
    final result = await TopicService.declineShareRequest(_currentTopic!.id);
    if (!mounted) return;
    _mutateState(() => _isHandlingShareRequest = false);
    if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      _mutateState(() => _currentTopic = updatedTopic);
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

  /// The topic's cards in alphabetical order, at most an export's cap, and how many it has.
  Future<ExportConceptIds> _fetchConceptIdsForTopicExport() async {
    final topic = _currentTopic;
    if (topic == null) return (ids: const <int>[], total: 0);
    const limit = FlashcardExportList.defaultMaxCards;
    final conceptIds = <int>[];
    final seen = <int>{};
    int? total;
    int currentPage = 1;
    bool hasMorePages = true;
    final userId = _resolvedDictionaryUserId(topic);
    while (hasMorePages && conceptIds.length < limit) {
      final result = await DictionaryService.instance.getDictionary(
        userId: userId,
        page: currentPage,
        pageSize: 100,
        sortBy: topic.cardsSortBy,
        visibleLanguageCodes: _languagesToShow,
        topicIds: [topic.id],
        includeWithoutTopic: false,
        includeTotalCount: currentPage == 1,
      );
      if (currentPage == 1) total = result['total'] as int?;
      final List<dynamic>? itemsData = result['items'] as List<dynamic>?;
      if (itemsData == null) break;
      for (final item in itemsData) {
        final conceptId = (item as Map<String, dynamic>)['concept_id'] as int?;
        if (conceptId != null &&
            conceptIds.length < limit &&
            seen.add(conceptId)) {
          conceptIds.add(conceptId);
        }
      }
      hasMorePages = result['has_next'] as bool? ?? false;
      currentPage++;
    }
    return (
      ids: conceptIds,
      total: (total == null || total < conceptIds.length)
          ? conceptIds.length
          : total,
    );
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
      topicId: topic.id,
      onOpenPremiumDrawer: () {
        if (!mounted) return;
        showPremiumComparisonDrawer(context);
      },
    );
  }
}
