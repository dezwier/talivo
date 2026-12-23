part of 'create_concept_section.dart';

/// Image-related actions for the create flow.
///
/// Owns the "generate caption from image" choice dialog and the actual
/// caption / generated-image RPCs against [ImageService]. Kept here as a
/// `part` so [_CreateConceptSectionState] stays focused on layout.
extension _CreateConceptSectionImageActions on _CreateConceptSectionState {
  Future<bool> _ensureAiImageCaptionQuota({required int units}) async {
    final l10n = AppLocalizations.of(context)!;
    final user = _controller.currentUser;
    if (user == null) return false;
    if (user.isAdmin) return true;

    final limits = await PlatformLimitsService.getLimits();
    if (!aiImageCaptionEnabledForUser(
      isAdmin: false,
      isSubscriber: user.isSubscriber,
      limits: limits,
    )) {
      if (mounted && !user.isSubscriber) {
        showPremiumComparisonDrawer(context, source: 'ai_image');
      }
      return false;
    }

    final quotaResult = await ImageService.getDailyQuota();
    if (quotaResult['success'] != true || quotaResult['data'] == null) {
      return true;
    }
    final data = quotaResult['data'] as Map<String, dynamic>;
    final limit = data['limit'] as int? ?? 0;
    final remaining = data['remaining_today'] as int?;
    if (limit <= 0) {
      if (mounted && !user.isSubscriber) {
        showPremiumComparisonDrawer(context, source: 'ai_image');
      }
      return false;
    }
    if (remaining != null && remaining < units) {
      if (!mounted) {
        return false;
      }
      if (!user.isSubscriber) {
        showPremiumComparisonDrawer(context, source: 'ai_image');
      } else {
        AppSnackbar.showWarning(
          context,
          l10n.grammarBreakdownDailyLimitReached,
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _showGenerateCaptionChoice(int tappedSlotIndex) async {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (!_controller.isLoggedIn ||
        _generatingCaptionSlotIndices.isNotEmpty ||
        _generatingImageSlotIndices.isNotEmpty) {
      return;
    }
    if (_controller.getSlotImage(tappedSlotIndex) == null) {
      AppSnackbar.showError(
        context,
        AppLocalizations.of(context)!.createGenerateCaptionAddImageFirst,
      );
      return;
    }
    if (!await _ensureAiImageCaptionQuota(units: 1)) return;
    if (!mounted) return;
    // Count slots with image and no caption; if only one, skip the choice dialog.
    final indicesWithoutCaption = <int>[];
    for (var i = 0;
        i < _controller.slotCount && i < _slotControllers.length;
        i++) {
      if (_controller.getSlotImage(i) != null &&
          _slotControllers[i].term.text.trim().isEmpty) {
        indicesWithoutCaption.add(i);
      }
    }
    if (indicesWithoutCaption.length == 1) {
      await _handleGenerateCaptions(onlyForSlotIndex: indicesWithoutCaption[0]);
      return;
    }
    if (!mounted) return;
    final theme = Theme.of(context);
    final choice = await showDialog<String>(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.createGenerateCaptionDialogTitle,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              Material(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => Navigator.of(context).pop('this'),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Icon(
                          Icons.image_outlined,
                          size: 24,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            l10n.createGenerateCaptionThisImageOnly,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 22,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Material(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => Navigator.of(context).pop('all'),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Icon(
                          Icons.collections_outlined,
                          size: 24,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            l10n.createGenerateCaptionAllWithoutCaption,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 22,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    l10n.commonCancelButton,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'this') {
      await _handleGenerateCaptions(onlyForSlotIndex: tappedSlotIndex);
    } else if (choice == 'all') {
      await _handleGenerateCaptions();
    }
  }

  Future<void> _handleGenerateCaptions({int? onlyForSlotIndex}) async {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (_generatingCaptionSlotIndices.isNotEmpty ||
        _generatingImageSlotIndices.isNotEmpty ||
        !_controller.isLoggedIn) {
      return;
    }
    final indices = <int>[];
    if (onlyForSlotIndex != null) {
      if (onlyForSlotIndex >= _controller.slotCount ||
          onlyForSlotIndex >= _slotControllers.length ||
          _controller.getSlotImage(onlyForSlotIndex) == null) {
        return;
      }
      indices.add(onlyForSlotIndex);
    } else {
      for (var i = 0;
          i < _controller.slotCount && i < _slotControllers.length;
          i++) {
        if (_controller.getSlotImage(i) != null &&
            _slotControllers[i].term.text.trim().isEmpty) {
          indices.add(i);
        }
      }
      if (indices.isEmpty) {
        AppSnackbar.showError(context, l10n.createGenerateCaptionsNoImages);
        return;
      }
    }

    if (!await _ensureAiImageCaptionQuota(units: indices.length)) return;
    if (!mounted) return;

    _mutateCreateSectionState(
        () => _generatingCaptionSlotIndices.addAll(indices));

    final langCode = _controller.currentUser?.langNative ?? 'en';
    String languageName = langCode;
    for (final lang in _controller.languages) {
      if (lang.code == langCode) {
        languageName = lang.name;
        break;
      }
    }
    final topicParts = <String>[];
    for (final t in _controller.selectedTopics) {
      topicParts.add(
          t.description?.trim().isNotEmpty == true ? t.description! : t.name);
    }
    final topicContext =
        topicParts.isEmpty ? '' : ' Topic context: ${topicParts.join('; ')}.';
    final contextPrompt =
        'Generate exactly one caption: a single full, natural sentence of 8 to 12 words. '
        'The caption can describe the image, be funny or witty, be something a person in the picture might say, or describe what is happening in the scene. '
        'The sentence must have at least a subject and a verb and be grammatically complete. '
        'Write in $languageName ($langCode). '
        'Output ONLY this one sentence—no quotes, no prefix, no suffix, no numbering, no extra text.'
        '$topicContext';

    if (!mounted) return;
    // A slot can go while the captions load (a create clears them): write
    // back to the slot's own fields, and drop a caption whose slot is gone.
    final targets = [for (final i in indices) _slotControllers[i]];
    void writeCaption(_SlotControllers target, String caption) {
      if (!_slotControllers.contains(target)) return;
      final text = caption.trim();
      target.term.text = text;
      target.term.selection = TextSelection(
        baseOffset: text.length,
        extentOffset: text.length,
      );
    }

    await runWithErrorSnackbar(
      context,
      () async {
        if (indices.length == 1) {
          final image = _controller.getSlotImage(indices[0])!;
          final caption = await ImageService.generateCaption(
            contextPrompt: contextPrompt,
            bytes: image.bytes,
            filename: image.filename,
          );
          if (!mounted) return;
          writeCaption(targets[0], caption);
        } else {
          final imageList = <({List<int> bytes, String filename})>[];
          for (final i in indices) {
            final image = _controller.getSlotImage(i)!;
            imageList.add((bytes: image.bytes, filename: image.filename));
          }
          final captions = await ImageService.generateCaptions(
            contextPrompt: contextPrompt,
            images: imageList,
          );
          if (!mounted) return;
          for (var j = 0; j < captions.length && j < targets.length; j++) {
            writeCaption(targets[j], captions[j]);
          }
        }
      },
      onSettle: () {
        if (mounted) {
          _mutateCreateSectionState(
              () => _generatingCaptionSlotIndices.clear());
        }
      },
    );
  }

  Future<void> _handleGenerateImageFromCaption(int slotIndex) async {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (!_controller.isLoggedIn ||
        _generatingCaptionSlotIndices.isNotEmpty ||
        _generatingImageSlotIndices.isNotEmpty) {
      return;
    }
    if (!await _ensureAiImageCaptionQuota(units: 1)) return;
    if (!mounted) return;
    if (slotIndex >= _controller.slotCount ||
        slotIndex >= _slotControllers.length) {
      return;
    }

    final caption = _slotControllers[slotIndex].term.text.trim();
    if (caption.isEmpty) {
      AppSnackbar.showError(context, l10n.createCaptionRequired);
      return;
    }

    // The slot itself, not its index: it can move or go during the request.
    final slot = _controller.slotAt(slotIndex);
    _mutateCreateSectionState(
        () => _generatingImageSlotIndices.add(slotIndex));
    try {
      final topicParts = <String>[];
      for (final t in _controller.selectedTopics) {
        topicParts.add(
          t.description?.trim().isNotEmpty == true
              ? t.description!.trim()
              : t.name,
        );
      }
      final topicDescription =
          topicParts.isEmpty ? null : topicParts.join('; ');
      final description = _slotControllers[slotIndex].description.text.trim();

      final result = await ImageService.generateImagePreview(
        term: caption,
        description: description.isEmpty ? null : description,
        topicDescription: topicDescription,
      );
      if (!mounted) return;
      if (result['success'] != true) {
        AppSnackbar.showError(
          context,
          (result['message'] as String?) ?? l10n.createImageUploadFailed,
        );
        return;
      }

      final dynamic generatedFile = result['data'];
      final bytes = List<int>.from(await generatedFile.readAsBytes() as List);
      if (!mounted) return;

      var filename = 'generated_image.jpg';
      final dynamic path = generatedFile.path;
      if (path is String && path.isNotEmpty) {
        final segments = path.split('/');
        if (segments.isNotEmpty && segments.last.isNotEmpty) {
          filename = segments.last;
        }
      }
      final index = _controller.indexOfSlot(slot);
      if (index < 0) return;
      _controller.setSlotImage(
        index,
        SelectedImageData(bytes: bytes, filename: filename),
      );
    } on NetworkException catch (e) {
      if (mounted) AppSnackbar.showError(context, e.message);
    } on ApiException catch (e) {
      if (mounted) AppSnackbar.showError(context, e.message);
    } catch (e) {
      if (mounted) {
        AppSnackbar.showError(
          context,
          toFriendlyNetworkMessage(
            e,
            fallback: l10n.createImageUploadFailed,
            offlineMessage: l10n.offlineReconnectToContinue,
          ),
        );
      }
    } finally {
      if (mounted) {
        _mutateCreateSectionState(
            () => _generatingImageSlotIndices.remove(slotIndex));
      }
    }
  }
}
