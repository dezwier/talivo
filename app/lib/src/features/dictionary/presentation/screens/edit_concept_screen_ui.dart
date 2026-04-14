part of 'edit_concept_screen.dart';

extension _EditConceptScreenStateUi on _EditConceptScreenState {
  Widget _buildTopicButtons(BuildContext context) {
    if (_controller.isLoadingTopics) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
            ),
          ),
        ),
      );
    }

    final topics = _controller.topics;
    return Wrap(
      spacing: _EditConceptScreenState._topicButtonGap,
      runSpacing: _EditConceptScreenState._topicButtonGap,
      children: [
        for (final topic in topics) _buildTopicButton(context, topic),
      ],
    );
  }

  Future<void> _pickPhotoDateTime() async {
    final initial = _controller.photoCreatedAt ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted) return;
    _controller.setPhotoCreatedAt(DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? 0,
      time?.minute ?? 0,
    ));
  }

  Widget _buildPhotoDateTimeField(BuildContext context) {
    final photoCreatedAt = _controller.photoCreatedAt;
    final formatter = DateFormat.yMd().add_Hm();
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _controller.isLoading ? null : _pickPhotoDateTime,
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(
              photoCreatedAt != null
                  ? formatter.format(photoCreatedAt)
                  : AppLocalizations.of(context)!.createSetPhotoDateAndTime,
            ),
          ),
        ),
        if (photoCreatedAt != null) ...[
          const SizedBox(width: 8),
          IconButton(
            onPressed:
                _controller.isLoading ? null : _controller.clearPhotoCreatedAt,
            icon: const Icon(Icons.clear),
            tooltip: AppLocalizations.of(context)!.commonClearTooltip,
          ),
        ],
      ],
    );
  }

  Widget _buildTopicButton(BuildContext context, Topic topic) {
    final isSelected = _controller.selectedTopics.any((t) => t.id == topic.id);

    return SizedBox(
      width: _EditConceptScreenState._topicButtonSize,
      height: _EditConceptScreenState._topicButtonSize,
      child: OutlinedButton(
        onPressed: () {
          _controller.toggleTopic(topic);
        },
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(_EditConceptScreenState._topicButtonSize,
              _EditConceptScreenState._topicButtonSize),
          side: BorderSide(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
          backgroundColor: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: Text(
          topic.icon != null && topic.icon!.isNotEmpty ? topic.icon! : '📁',
          style:
              TextStyle(fontSize: AppTypography.scaleFontSize(20), height: 1.0),
        ),
      ),
    );
  }

  Widget _buildImageEditor(BuildContext context) {
    final pending = _controller.pendingImageSelection;
    Widget preview;
    if (pending != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          pending.bytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        ),
      );
    } else {
      preview = ConceptImageWidget(
        item: widget.item,
        showEditButtons: false,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final imageSize = math.min(constraints.maxWidth * 0.5, 300.0);
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: imageSize,
            height: imageSize,
            child: Stack(
              children: [
                Positioned.fill(child: preview),
                Positioned(
                  top: 8,
                  right: 4,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildImageOverlayButton(
                        icon: Icons.auto_awesome,
                        onTap: _isBusy ? null : _generateImageFromCaption,
                        isLoading: _isGeneratingImage,
                      ),
                      const SizedBox(width: 4),
                      _buildImageOverlayButton(
                        icon: Icons.photo_library,
                        onTap: _isBusy ? null : _pickImageFromGallery,
                        isLoading: _isPickingImage,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildImageOverlayButton({
    required IconData icon,
    required VoidCallback? onTap,
    bool isLoading = false,
  }) {
    final isDisabled = onTap == null || isLoading;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: isDisabled ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: isDisabled
                ? Colors.black.withValues(alpha: 0.2)
                : Colors.black.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(4),
          ),
          child: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Icon(
                  icon,
                  color: isDisabled
                      ? Colors.white.withValues(alpha: 0.5)
                      : Colors.white,
                  size: 18,
                ),
        ),
      ),
    );
  }

  Widget _buildLanguageRows(BuildContext context) {
    if (_controller.languageLemmaStates.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final state in _controller.languageLemmaStates) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 72,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 0, right: 4),
                          child: LanguageFlagWidget(
                              languageCode: state.languageCode, size: 25),
                        ),
                        Transform.translate(
                          offset: const Offset(0, 0),
                          child: Checkbox(
                            value: state.autogenerate,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onChanged: _isBusy
                                ? null
                                : (value) {
                                    _controller.setLanguageAutogenerate(
                                      state.languageCode,
                                      value ?? true,
                                    );
                                  },
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Autogenerate',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            height: 1.0,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  children: [
                    for (final scriptState in state.scriptStates) ...[
                      TextField(
                        controller: scriptState.textController,
                        enabled: !_isBusy && !state.autogenerate,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: scriptState.scriptName,
                          hintText: scriptState.isDefault
                              ? 'Default script text'
                              : 'Script text',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      if (scriptState != state.scriptStates.last)
                        const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (state.scriptStates.length > 1)
            Padding(
              padding: const EdgeInsets.only(left: 78),
              child: Row(
                children: [
                  Icon(
                    Icons.translate,
                    size: 14,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Script-specific fields for this language.',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          if (state.scriptStates.length > 1) const SizedBox(height: 4),
          if (state.hasMissingScriptText)
            Padding(
              padding: const EdgeInsets.only(left: 78),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: Theme.of(context).colorScheme.tertiary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Missing script text. This language will regenerate on save.',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.82),
                          ),
                    ),
                  ),
                ],
              ),
            ),
          if (state.hasMissingScriptText) const SizedBox(height: 4),
        ],
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildImageEditor(context),
            const SizedBox(height: 16),
            // Term field (caption)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller.termController,
              builder: (context, value, _) {
                const maxTerm = 200;
                final len = value.text.length;
                return TextField(
                  controller: _controller.termController,
                  maxLength: maxTerm,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)!.createCaptionLabel,
                    hintText: AppLocalizations.of(context)!
                        .createEditConceptCaptionHint,
                    border: const OutlineInputBorder(),
                    counterText: len >= maxTerm ? '$len / $maxTerm' : '',
                  ),
                  enabled: !_isBusy,
                );
              },
            ),
            // Phrase-changed quota info (only when term differs from original)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller.termController,
              builder: (context, value, _) {
                final phraseChanged =
                    value.text.trim() != (widget.item.conceptTerm ?? '').trim();
                final shouldCheckQuota =
                    phraseChanged && _hasAutogenerateEnabled;
                if (!shouldCheckQuota) return const SizedBox.shrink();
                if (!phraseChanged) return const SizedBox.shrink();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted &&
                      !_quotaLoading &&
                      !_quotaLoadedForPhraseChange) {
                    _loadQuotaForPhraseChange();
                  }
                });
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _remainingToday != null && _remainingToday! <= 0
                            ? Theme.of(context).colorScheme.errorContainer
                            : Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _remainingToday != null && _remainingToday! <= 0
                                ? Icons.warning_amber_rounded
                                : Icons.info_outline,
                            size: 20,
                            color: _remainingToday != null &&
                                    _remainingToday! <= 0
                                ? Theme.of(context).colorScheme.onErrorContainer
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _quotaLoading
                                ? Text(
                                    AppLocalizations.of(context)!
                                        .commonCheckingQuota,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface
                                              .withValues(alpha: 0.7),
                                        ),
                                  )
                                : _remainingToday != null &&
                                        _remainingToday! <= 0
                                    ? Text(
                                        AppLocalizations.of(context)!
                                            .createEditQuotaExceededMessage,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onErrorContainer,
                                            ),
                                      )
                                    : _remainingToday != null
                                        ? Text(
                                            _dailyLimit != null
                                                ? AppLocalizations.of(context)!
                                                    .createEditQuotaInfoWithLimit(
                                                        _remainingToday
                                                            .toString(),
                                                        _dailyLimit.toString())
                                                : AppLocalizations.of(context)!
                                                    .createEditQuotaInfoNoLimit(
                                                        _remainingToday
                                                            .toString()),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                      .withValues(alpha: 0.8),
                                                ),
                                          )
                                        : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 2),
            Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
              ),
              child: ExpansionTile(
                dense: true,
                visualDensity: const VisualDensity(vertical: -3),
                minTileHeight: 32,
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                collapsedShape: const Border(),
                trailing: const SizedBox.shrink(),
                onExpansionChanged: (expanded) {
                  _mutateState(() => _isAdvancedExpanded = expanded);
                },
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.createAdvancedLabel,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _isAdvancedExpanded
                          ? Icons.keyboard_arrow_down
                          : Icons.keyboard_arrow_right,
                      size: 18,
                    ),
                  ],
                ),
                children: [
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller.descriptionController,
                    builder: (context, value, _) {
                      const maxDescription = 500;
                      final len = value.text.length;
                      return TextField(
                        controller: _controller.descriptionController,
                        maxLength: maxDescription,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 5,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context)!
                              .createDescriptionLabel,
                          hintText: AppLocalizations.of(context)!
                              .createEditConceptDescriptionHint,
                          border: const OutlineInputBorder(),
                          counterText: len >= maxDescription
                              ? '$len / $maxDescription'
                              : '',
                        ),
                        enabled: !_isBusy,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller.attributionController,
                    builder: (context, value, _) {
                      const maxAttribution = 200;
                      final len = value.text.length;
                      return TextField(
                        controller: _controller.attributionController,
                        maxLength: maxAttribution,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context)!
                              .createAttributionLabel,
                          hintText: AppLocalizations.of(context)!
                              .createAttributionHint,
                          border: const OutlineInputBorder(),
                          counterText: len >= maxAttribution
                              ? '$len / $maxAttribution'
                              : '',
                        ),
                        enabled: !_isBusy,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    AppLocalizations.of(context)!.navTopicIslands,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6),
                        ),
                  ),
                  const SizedBox(height: 8),
                  _buildTopicButtons(context),
                  const SizedBox(height: 12),
                  Text(
                    AppLocalizations.of(context)!.createPhotoDateAndTimeLabel,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6),
                        ),
                  ),
                  const SizedBox(height: 8),
                  _buildPhotoDateTimeField(context),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _buildLanguageRows(context),

            // Error message
            if (_controller.errorMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _controller.errorMessage!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildFooter(BuildContext context) {
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + keyboardInset),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _controller.termController,
        builder: (context, termValue, _) {
          final phraseChanged =
              termValue.text.trim() != (widget.item.conceptTerm ?? '').trim();
          final saveDisabled = phraseChanged &&
              _hasAutogenerateEnabled &&
              _remainingToday != null &&
              _remainingToday! <= 0;
          return ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              if (_isBusy) {
                return Row(
                  children: [
                    TextButton(
                      onPressed: null,
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      child: const Text('Delete card'),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(
                          const EditResult(
                              success: false,
                              phraseChanged: false,
                              hadLemmaMutations: false)),
                      child: Text(
                          AppLocalizations.of(context)!.commonCancelButton),
                    ),
                    const SizedBox(width: 8),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.0),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  TextButton(
                    onPressed: _handleDeleteCard,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: const Text('Delete card'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(const EditResult(
                        success: false,
                        phraseChanged: false,
                        hadLemmaMutations: false)),
                    child:
                        Text(AppLocalizations.of(context)!.commonCancelButton),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: saveDisabled ? null : _handleSave,
                    child: Text(AppLocalizations.of(context)!.commonSaveButton),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
