part of 'dictionary_item.dart';

String? _parsedScriptLabelFromHint(String? hint) {
  if (hint == null) return null;
  final t = hint.trim();
  final m = RegExp(r'^script:\s*(.+)$', caseSensitive: false).firstMatch(t);
  return m?.group(1)?.trim();
}

extension _DictionaryItemFace on _DictionaryItemWidgetState {
  static const Color _evaluationSuccessColor = Color(0xFF3B7A57);
  static const Color _evaluationErrorColor = Color(0xFF8C4A4A);
  static const Color _evaluationNeutralColor = Color(0xFF5F6B7A);

  /// Placeholder until [ _asymComputedBackAspectRatio ] is measured; same as max cap.
  static const double _kAsymBackImageAspectBeforeMeasure =
      _DictionaryItemWidgetState._kAsymBackImageAspectMax;

  Widget _buildDummyCardImage(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.zero,
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        dictionaryLoggedOutDummyImageAsset,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      ),
    );
  }

  Widget _buildCollectorImage(BuildContext context) {
    final fadeColor = Theme.of(context).colorScheme.surface;
    final fadeStops = _DictionaryItemWidgetState._imageBottomFadeStopFactors
        .map((factor) =>
            factor * _DictionaryItemWidgetState._imageBottomFadePortion)
        .toList(growable: false);

    final imageStack = ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned.fill(
            child: widget.item.conceptId == 0
                ? _buildDummyCardImage(context)
                : ConceptImageWidget(
                    item: widget.item,
                    onItemUpdated: (updatedItem) {
                      widget.onItemUpdated?.call(updatedItem);
                    },
                    showEditButtons: false,
                    onEditButtonsChanged: () {},
                    edgeToEdge: true,
                  ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      fadeColor,
                      fadeColor.withValues(alpha: 0.96),
                      fadeColor.withValues(alpha: 0.86),
                      fadeColor.withValues(alpha: 0.70),
                      fadeColor.withValues(alpha: 0.50),
                      fadeColor.withValues(alpha: 0.32),
                      fadeColor.withValues(alpha: 0.18),
                      fadeColor.withValues(alpha: 0.08),
                      fadeColor.withValues(alpha: 0.02),
                      fadeColor.withValues(alpha: 0),
                    ],
                    stops: fadeStops,
                  ),
                ),
              ),
            ),
          ),
          if (_showActionOverlay)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _hideActionOverlay,
                child: Center(
                  child: Builder(
                    builder: (context) {
                      final l10n = AppLocalizations.of(context)!;
                      final theme = Theme.of(context);

                      Widget circleAction({
                        required bool enabled,
                        required String enabledTooltip,
                        required String disabledHint,
                        required IconData icon,
                        required Future<void> Function(BuildContext buttonContext)
                            onEnabled,
                        required void Function(BuildContext buttonContext)
                            onDisabled,
                      }) {
                        final iconColor = enabled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface
                                .withValues(alpha: 0.38);
                        final tip = enabled ? enabledTooltip : disabledHint;
                        return Tooltip(
                          message: tip.isNotEmpty ? tip : enabledTooltip,
                          child: Semantics(
                            button: true,
                            enabled: enabled,
                            label: tip.isNotEmpty ? tip : enabledTooltip,
                            child: Builder(
                              builder: (buttonContext) {
                                return Material(
                                  color: theme.colorScheme.surface
                                      .withValues(alpha: 0.94),
                                  shape: const CircleBorder(),
                                  elevation: 8,
                                  shadowColor:
                                      Colors.black.withValues(alpha: 0.35),
                                  child: InkWell(
                                    onTap: () async {
                                      if (enabled) {
                                        await onEnabled(buttonContext);
                                      } else {
                                        onDisabled(buttonContext);
                                      }
                                    },
                                    customBorder: const CircleBorder(),
                                    child: SizedBox(
                                      width: 52,
                                      height: 52,
                                      child: Opacity(
                                        opacity: enabled ? 1 : 0.5,
                                        child: Icon(
                                          icon,
                                          size: 24,
                                          color: iconColor,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      }

                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          circleAction(
                            enabled: widget.editEnabled,
                            enabledTooltip: l10n.commonEditButton,
                            disabledHint: widget.editDisabledMessage,
                            icon: Icons.settings_rounded,
                            onEnabled: (_) async => _onEditActionTap(),
                            onDisabled: (ctx) {
                              if (widget.editDisabledMessage.isNotEmpty) {
                                _showNeutralTooltipAbove(
                                  ctx,
                                  widget.editDisabledMessage,
                                  duration: const Duration(seconds: 5),
                                );
                              }
                            },
                          ),
                          const SizedBox(width: 12),
                          circleAction(
                            enabled: widget.learnEnabled,
                            enabledTooltip: l10n.learnStartLesson,
                            disabledHint: widget.learnDisabledMessage,
                            icon: Icons.school_rounded,
                            onEnabled: _onLearnActionTap,
                            onDisabled: (ctx) {
                              if (widget.learnDisabledMessage.isNotEmpty) {
                                _showNeutralTooltipAbove(
                                  ctx,
                                  widget.learnDisabledMessage,
                                );
                              }
                            },
                          ),
                          const SizedBox(width: 12),
                          circleAction(
                            enabled: widget.reportEnabled,
                            enabledTooltip: l10n.dictionaryLongPressReport,
                            disabledHint: widget.reportDisabledMessage,
                            icon: Icons.flag_outlined,
                            onEnabled: (_) async => _onReportActionTap(),
                            onDisabled: (ctx) {
                              if (widget.reportDisabledMessage.isNotEmpty) {
                                _showNeutralTooltipAbove(
                                  ctx,
                                  widget.reportDisabledMessage,
                                );
                              }
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return imageStack;
  }

  String? _conceptMetaText() {
    final attribution = widget.item.conceptAttribution?.trim();
    if (attribution != null && attribution.isNotEmpty) {
      return attribution;
    }
    if (widget.item.photoCreatedAt != null) {
      return DateFormat('dd-MM-yyyy').format(widget.item.photoCreatedAt!);
    }
    return null;
  }

  Widget _buildCenteredConceptMetadata(
    BuildContext context, {
    required bool includeTutorialWrappers,
  }) {
    final metaText = _conceptMetaText();
    final showTopicIcons = widget.showTopicIconsInCenteredMetadata;
    final hasTopics = showTopicIcons && widget.item.topics.isNotEmpty;
    if (!hasTopics && metaText == null) return const SizedBox.shrink();

    final baseColor = Theme.of(context).colorScheme.onSurface;
    final metaStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: baseColor.withValues(alpha: 0.62),
        );
    final metaBaseline = (metaStyle?.fontSize ?? 12).toDouble();
    final topicWidgets = hasTopics
        ? widget.item.topics.map<Widget>((topic) {
            final icon =
                topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                    ? topic['icon'] as String
                    : '📁';
            final topicTitleRaw = (topic['title'] ??
                    topic['name'] ??
                    topic['label'] ??
                    topic['topic'] ??
                    '')
                .toString()
                .trim();
            final showTitleWithIcon = metaText == null && topicTitleRaw.isNotEmpty;

            final iconOnlyWidget = Baseline(
              baseline: metaBaseline,
              baselineType: TextBaseline.alphabetic,
              child: Text(
                icon,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 18,
                    ),
              ),
            );
            final iconWithTitleWidget = Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                iconOnlyWidget,
                const SizedBox(width: 2),
                Baseline(
                  baseline: metaBaseline,
                  baselineType: TextBaseline.alphabetic,
                  child: Text(topicTitleRaw, style: metaStyle),
                ),
              ],
            );
            final displayWidget =
                showTitleWithIcon ? iconWithTitleWidget : iconOnlyWidget;
            if (widget.onTopicTap == null) return displayWidget;
            return InkWell(
              onTap: () => widget.onTopicTap!(topic),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 1),
                child: displayWidget,
              ),
            );
          }).toList(growable: false)
        : const <Widget>[];

    return _wrapConceptInfo(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 9,
            children: [
              ...topicWidgets,
              if (hasTopics && metaText != null)
                Baseline(
                  baseline: metaBaseline,
                  baselineType: TextBaseline.alphabetic,
                  child: Text(
                    '•',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: baseColor.withValues(alpha: 0.62),
                        ),
                  ),
                ),
              if (metaText != null)
                Baseline(
                  baseline: metaBaseline,
                  baselineType: TextBaseline.alphabetic,
                  child: Text(
                    metaText,
                    textAlign: TextAlign.center,
                    style: metaStyle,
                  ),
                ),
            ],
          ),
        ],
      ),
      includeTutorialWrappers: includeTutorialWrappers,
    );
  }

  String? _resolveFaceLanguageCode({required bool isFront}) {
    // Front/back must follow visibility selection order exactly.
    // Selection order convention:
    // - first selected language -> back
    // - second selected language -> front
    //
    // This keeps the default startup behavior (native first, learning second)
    // as native-on-back and learning-on-front, while allowing any two chosen
    // languages to drive face rendering without native/learning overrides.
    final orderedVisibleCodes = <String>[];
    for (final rawCode in widget.languagesToShow) {
      final normalized = rawCode.trim().toLowerCase();
      if (normalized.isEmpty || orderedVisibleCodes.contains(normalized)) {
        continue;
      }
      orderedVisibleCodes.add(normalized);
    }

    if (orderedVisibleCodes.isNotEmpty) {
      if (orderedVisibleCodes.length == 1) {
        return orderedVisibleCodes.first;
      }
      return isFront ? orderedVisibleCodes[1] : orderedVisibleCodes.first;
    }

    // Defensive fallback for unexpected states (e.g. empty visibility list).
    final cardCodes = widget.item.cards
        .map((card) => card.languageCode.trim().toLowerCase())
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (cardCodes.isEmpty) return null;
    return cardCodes.first;
  }

  /// Learning-lemma breakdown on the explanation back (hub Cards learning stack).
  Widget _hubLearningLemmaGrammarSection(BuildContext context) {
    return Builder(
      builder: (context) {
        final user = context.read<AuthProvider?>()?.currentUser;
        final isMissingLemmaGeneratingForConcept = _generatingMissingLemmaKeys
            .any((key) => key.startsWith('${widget.item.conceptId}_'));
        final isAwaitingAutoGrammarForConcept =
            _isAwaitingAutoGrammarForConcept(widget.item.conceptId);
        return DictionaryBackGrammarSection(
          learningCard: widget.item.learningLemmaForGrammarBreakdown(
            userLangLearning: user?.langLearning,
            userLangNative: user?.langNative,
            targetLanguageCodeFallback: widget.targetLanguageCode,
          ),
          optimisticBreakdown: _optimisticLearningGrammarBreakdown,
          isAwaitingGeneratedLemma:
              isMissingLemmaGeneratingForConcept ||
              isAwaitingAutoGrammarForConcept,
          onBreakdownGenerated: _onOptimisticGrammarBreakdownGenerated,
          onRefreshConcept: () async {
            final cb = widget.onRefreshConcept;
            if (cb != null) await cb(widget.item.conceptId);
          },
        );
      },
    );
  }

  Widget _buildCardFace(
    BuildContext context, {
    required String? languageCode,
    required bool isFrontFace,
    required DictionaryFacePresentationMode presentationMode,
    required bool includeTutorialWrappers,
    bool includeAsymmetricExpandFooter = false,
    bool asymBackMeasureRestOnly = false,
  }) {
    final faceIdentity = isFrontFace ? 'front' : 'back';
    final faceContent = _buildSingleLanguageFaceContent(
      context,
      languageCode: languageCode,
      includeTutorialWrappers: includeTutorialWrappers,
      faceIdentity: faceIdentity,
      presentationMode: presentationMode,
      asymBackMeasureRestOnly: asymBackMeasureRestOnly,
    );

    final skipHubFaceScroll = widget.useHubScrollableFaces &&
        includeTutorialWrappers &&
        presentationMode == DictionaryFacePresentationMode.immersion;

    final Widget scrollOrPlain =
        widget.useHubScrollableFaces && includeTutorialWrappers && !skipHubFaceScroll
            ? LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    clipBehavior: Clip.hardEdge,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minWidth: constraints.maxWidth,
                      ),
                      child: faceContent,
                    ),
                  );
                },
              )
            : faceContent;

    // Asymmetric back: use a scroll viewport with [NeverScrollableScrollPhysics] so tall content
    // does not trigger RenderFlex overflow; gestures still do not scroll the face.
    // Overlays: bottom gradient (collapsed) and collapse control (expanded); show-more when needed.
    final Widget paddedInner = widget.useHubScrollableFaces &&
            includeTutorialWrappers &&
            includeAsymmetricExpandFooter &&
            !isFrontFace
        ? LayoutBuilder(
            builder: (context, constraints) {
              final fh = _asymFrontIntrinsicHeight;
              final bh = _asymBackIntrinsicHeight;
              final needsExpandChrome =
                  fh != null && bh != null && bh > fh + 20;

              if (!needsExpandChrome && !_asymCardExpanded) {
                return SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  clipBehavior: Clip.hardEdge,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: constraints.maxWidth,
                    ),
                    child: faceContent,
                  ),
                );
              }

              final theme = Theme.of(context);
              final surface = theme.colorScheme.surface;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.hardEdge,
                        children: [
                          Positioned.fill(
                            child: Padding(
                              padding: EdgeInsets.only(
                                bottom: _asymCardExpanded
                                    ? _DictionaryItemWidgetState
                                        ._kAsymExpandStripHeight
                                    : 0,
                              ),
                              child: SingleChildScrollView(
                                physics: const NeverScrollableScrollPhysics(),
                                clipBehavior: Clip.hardEdge,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    minWidth: constraints.maxWidth,
                                  ),
                                  child: faceContent,
                                ),
                              ),
                            ),
                          ),
                          if (!_asymCardExpanded && needsExpandChrome)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 40,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        surface.withValues(alpha: 0),
                                        surface.withValues(alpha: 0.98),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (_asymCardExpanded)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Material(
                                color: Colors.transparent,
                                child: Center(
                                  child: _buildAsymmetricExpandFooter(
                                    context,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (!_asymCardExpanded)
                    _buildAsymmetricExpandFooter(context),
                ],
              );
            },
          )
        : scrollOrPlain;

    return Container(
      key: ValueKey<String>(
        'dictionary_face_${isFrontFace ? 'front' : 'back'}_'
        '${languageCode ?? 'none'}_${presentationMode.name}_'
        '${includeTutorialWrappers ? 'visible' : 'measure'}',
      ),
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: widget.showImage
            ? null
            : Border.all(
                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
                width: 1,
              ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            spreadRadius: 0.2,
            offset: const Offset(0, 0),
          ),
        ],
      ),
      child: widget.showImage
          ? paddedInner
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: paddedInner,
            ),
    );
  }

  Widget _buildSingleLanguageFaceContent(
    BuildContext context, {
    required String? languageCode,
    required bool includeTutorialWrappers,
    required String faceIdentity,
    required DictionaryFacePresentationMode presentationMode,
    bool asymBackMeasureRestOnly = false,
  }) {
    final languageSection = _buildSingleLanguageSection(
      context,
      languageCode: languageCode,
      faceIdentity: faceIdentity,
      includeTutorialWrappers: includeTutorialWrappers,
      presentationMode: presentationMode,
    );
    if (widget.showImage) {
      final compactImageBack =
          presentationMode == DictionaryFacePresentationMode.explanation &&
              faceIdentity == 'back';
      final testingImmersionBack = widget.flashcardFacePair.isTestingStack &&
          presentationMode == DictionaryFacePresentationMode.immersion &&
          faceIdentity == 'back';
      final testingImmersionBottomSpacing = testingImmersionBack ? 0.0 : 0.0;
      final useCompactBackImageLayout = compactImageBack || testingImmersionBack;
      if (useCompactBackImageLayout && asymBackMeasureRestOnly) {
        // Off-screen rest height for [avail = fh - hRest].
        return Padding(
          // Must mirror visible compact-back tail exactly so asymmetric image height
          // can shrink to keep the full content (including 16px bottom padding) in bounds.
          padding: EdgeInsets.fromLTRB(
            16,
            10,
            16,
            compactImageBack ? 0 : 16,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.showConceptInfo)
                Center(
                  child: _buildCenteredConceptMetadata(
                    context,
                    includeTutorialWrappers: includeTutorialWrappers,
                  ),
                ),
              if (widget.showConceptInfo)
                SizedBox(
                  height: presentationMode ==
                          DictionaryFacePresentationMode.explanation
                      ? 10
                      : 10,
                ),
              if (widget.showConceptInfo)
                Center(
                  child: SizedBox(
                    width: 180,
                    child: Row(
                      children: [
                        Expanded(
                          child: Divider(
                            height: 1,
                            thickness: 0.8,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.12),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.circle,
                            size: 4,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.22),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            height: 1,
                            thickness: 0.8,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (widget.showConceptInfo) const SizedBox(height: 10),
              ..._wrapLemmas(
                [languageSection],
                includeTutorialWrappers: includeTutorialWrappers,
              ),
              if (testingImmersionBottomSpacing > 0)
                SizedBox(height: testingImmersionBottomSpacing),
            ],
          ),
        );
      }
      final useExpandedHubImmersionImage = widget.useHubScrollableFaces &&
          includeTutorialWrappers &&
          presentationMode == DictionaryFacePresentationMode.immersion &&
          !testingImmersionBack;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (useExpandedHubImmersionImage)
            Expanded(
              child: _buildCollectorImage(
                context,
              ),
            )
          else
            AspectRatio(
              aspectRatio: useCompactBackImageLayout
                  ? (_asymComputedBackAspectRatio ??
                      _kAsymBackImageAspectBeforeMeasure)
                  : 1.0,
              child: _buildCollectorImage(
                context,
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              compactImageBack ? 8 : 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.showConceptInfo)
                  Center(
                    child: _buildCenteredConceptMetadata(
                      context,
                      includeTutorialWrappers: includeTutorialWrappers,
                    ),
                  ),
                if (widget.showConceptInfo)
                  SizedBox(
                    height: presentationMode ==
                            DictionaryFacePresentationMode.explanation
                        ? 10
                        : 10,
                  ),
                if (widget.showConceptInfo)
                  Center(
                    child: SizedBox(
                      width: 180,
                      child: Row(
                        children: [
                          Expanded(
                            child: Divider(
                              height: 1,
                              thickness: 0.8,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.12),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(
                              Icons.circle,
                              size: 4,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.22),
                            ),
                          ),
                          Expanded(
                            child: Divider(
                              height: 1,
                              thickness: 0.8,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (widget.showConceptInfo)
                  SizedBox(
                    height: presentationMode ==
                            DictionaryFacePresentationMode.explanation
                        ? 4
                        : 10,
                  ),
                ..._wrapLemmas(
                  [languageSection],
                  includeTutorialWrappers: includeTutorialWrappers,
                ),
                if (testingImmersionBottomSpacing > 0)
                  SizedBox(height: testingImmersionBottomSpacing),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showConceptInfo)
          _wrapConceptInfo(
            DictionaryItemOverviewConceptInfo(
              item: widget.item,
              onTopicTap: widget.onTopicTap,
            ),
            includeTutorialWrappers: includeTutorialWrappers,
          ),
        if (widget.showConceptInfo) const SizedBox(height: 12),
        ..._wrapLemmas(
          [languageSection],
          includeTutorialWrappers: includeTutorialWrappers,
        ),
      ],
    );
  }

  Widget _buildSingleLanguageSection(
    BuildContext context, {
    required String? languageCode,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    required DictionaryFacePresentationMode presentationMode,
  }) {
    if (languageCode == null || languageCode.trim().isEmpty) {
      return _buildMissingLanguageSection(context);
    }
    final normalized = languageCode.trim().toLowerCase();
    final card = widget.item.getCardByLanguage(languageCode.trim()) ??
        widget.item.getCardByLanguage(normalized);
    if (card != null) {
      return _buildLanguageSection(
        context,
        card: card,
        languageCode: card.languageCode,
        faceIdentity: faceIdentity,
        includeTutorialWrappers: includeTutorialWrappers,
        presentationMode: presentationMode,
        lemmaAudioAutoPlay: widget.autoPlayImmersionFaceAudio &&
            presentationMode == DictionaryFacePresentationMode.immersion,
      );
    }
    return _buildPlaceholderSection(
      context,
      languageCode: normalized,
      conceptId: widget.item.conceptId,
    );
  }

  Widget _buildMissingLanguageSection(BuildContext context) {
    return Text(
      'Language unavailable for this side',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            fontStyle: FontStyle.italic,
          ),
    );
  }

  Widget _wrapConceptInfo(
    Widget child, {
    required bool includeTutorialWrappers,
  }) {
    if (!includeTutorialWrappers || widget.tutorialConceptInfoKey == null) {
      return child;
    }
    return RepaintBoundary(key: widget.tutorialConceptInfoKey, child: child);
  }

  List<Widget> _wrapLemmas(
    List<Widget> children, {
    required bool includeTutorialWrappers,
  }) {
    if (!includeTutorialWrappers || widget.tutorialLemmasKey == null) {
      return children;
    }
    return [
      RepaintBoundary(
        key: widget.tutorialLemmasKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    ];
  }

  Widget _buildLanguageSection(
    BuildContext context, {
    required DictionaryCard card,
    required String languageCode,
    required String faceIdentity,
    required bool includeTutorialWrappers,
    required DictionaryFacePresentationMode presentationMode,
    bool forceMutedTitle = false,
    bool lemmaAudioAutoPlay = false,
  }) {
    final normalizedLanguageCode = languageCode.trim().toLowerCase();
    final showGender =
        widget.languagesWithGender.contains(normalizedLanguageCode);
    final showArticle =
        widget.languagesWithMultipleArticles.contains(normalizedLanguageCode);
    final evaluation = widget.evaluationData;

    bool langMatchesEval(String norm) {
      final ev = evaluation;
      return ev != null && ev.languageCode.trim().toLowerCase() == norm;
    }

    String? evalPrimary(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      return e.isNeutral
          ? e.correctText.trim()
          : e.isSuccess
              ? e.correctText.trim()
              : e.layout == DictionaryItemEvaluationLayout.stacked
                  ? e.correctText.trim()
                  : e.enteredText.trim();
    }

    Color? evalPrimaryColor(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      return e.isNeutral
          ? _evaluationNeutralColor
          : e.isSuccess
              ? _evaluationSuccessColor
              : e.layout == DictionaryItemEvaluationLayout.stacked
                  ? _evaluationSuccessColor
                  : _evaluationErrorColor;
    }

    String? evalSecondary(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      if (e.layout == DictionaryItemEvaluationLayout.stacked) return null;
      return e.correctText.trim();
    }

    Color? evalSecondaryColor(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      return _evaluationSuccessColor;
    }

    bool evalStacked(bool applies) {
      if (!applies || evaluation == null) return false;
      final e = evaluation;
      return !e.isSuccess &&
          !e.isNeutral &&
          e.layout == DictionaryItemEvaluationLayout.stacked;
    }

    String? evalTopLine(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      if (e.layout != DictionaryItemEvaluationLayout.stacked) return null;
      return e.enteredText.trim();
    }

    Color? evalTopLineColor(bool applies) {
      if (!applies || evaluation == null) return null;
      final e = evaluation;
      if (e.isSuccess || e.isNeutral) return null;
      if (e.layout != DictionaryItemEvaluationLayout.stacked) return null;
      return _evaluationErrorColor;
    }

    bool evalForceSecondaryInline(bool applies) {
      if (!applies) return false;
      final ev = evaluation;
      if (ev == null) return false;
      return ev.layout == DictionaryItemEvaluationLayout.sideBySide;
    }

    final grammarStateKey = _faceGrammarStateKey(
      faceIdentity: faceIdentity,
      languageCode: languageCode,
      cardId: card.id,
    );
    final isExplanationFace =
        presentationMode == DictionaryFacePresentationMode.explanation;

    if (isExplanationFace) {
      const explanationWordTitleScale = 1.18;
      // Hide IPA + word metadata strip for native-language lemmas on asymmetric back.
      bool asymBackLemmaExtraInfo(String rowLangCode) {
        final src = (widget.sourceLanguageCode ?? '').trim().toLowerCase();
        if (src.isEmpty) return widget.showExtraInfo;
        if (rowLangCode.trim().toLowerCase() == src) return false;
        return widget.showExtraInfo;
      }

      final learningRaw = (widget.targetLanguageCode ?? '').trim();
      final learningNorm = learningRaw.toLowerCase();
      final learningCard = learningRaw.isEmpty
          ? null
          : widget.item.getCardByLanguage(learningRaw) ??
              widget.item.getCardByLanguage(learningNorm);
      final showLearningRow = learningCard != null &&
          learningRaw.isNotEmpty &&
          learningNorm != normalizedLanguageCode;

      final learningApplies = langMatchesEval(learningNorm);
      final nativeApplies = langMatchesEval(normalizedLanguageCode);
      final learningMutedColor =
          Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.58);

      final learnShowGender =
          widget.languagesWithGender.contains(learningNorm);
      final learnShowArticle =
          widget.languagesWithMultipleArticles.contains(learningNorm);

      late final List<Widget> lemmaBlocks;
      if (showLearningRow) {
        final lc = learningCard;
        final bothWords = card.entryKind?.trim().toLowerCase() == 'word' &&
            lc.entryKind?.trim().toLowerCase() == 'word';

        if (bothWords) {
          final theme = Theme.of(context);
          final titleLarge = theme.textTheme.titleLarge;
          final immersionWordSize = AppTypography.scaleFontSize(
            (titleLarge?.fontSize ?? 22) * 0.95,
          ) *
              explanationWordTitleScale;
          final baseStyle = titleLarge?.copyWith(
                fontSize: immersionWordSize,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
                fontFamily: 'tt_ramilas',
              ) ??
              TextStyle(
                fontSize: immersionWordSize,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
                fontFamily: 'tt_ramilas',
              );
          final syncedFlagSize =
              (baseStyle.fontSize ?? immersionWordSize).clamp(16.0, 34.0);
          final neutral = theme.colorScheme.onSurface;

          var nativeDisplayText = evalPrimary(nativeApplies) ??
              dictionaryLemmaSentenceCase(
                dictionaryCardPrimaryTitleText(
                  card: card,
                  languageCode: languageCode,
                  suppressScriptTexts: nativeApplies,
                  targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
                  enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
                ),
              );
          var learningDisplayText = evalPrimary(learningApplies) ??
              dictionaryLemmaSentenceCase(
                dictionaryCardPrimaryTitleText(
                  card: lc,
                  languageCode: learningRaw,
                  suppressScriptTexts: learningApplies,
                  targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
                  enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
                ),
              );
          final learningEv = learningRaw.trim().toLowerCase() == 'ev';
          final nativeEv = languageCode.trim().toLowerCase() == 'ev';
          if (nativeEv) {
            nativeDisplayText = transcribeToTengwar(nativeDisplayText);
          }
          if (learningEv) {
            learningDisplayText = transcribeToTengwar(learningDisplayText);
          }
          nativeDisplayText =
              nativeDisplayText.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();
          learningDisplayText =
              learningDisplayText.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();

          final scaleLearningRow = applyLearningScriptDbFontSizingForLemma(
            lemmaLanguageCode: learningRaw,
            sessionLearningLanguageCode: widget.targetLanguageCode,
            entryKind: lc.entryKind,
          );
          final userForScriptSizing =
              context.read<AuthProvider?>()?.currentUser;
          final learningRowFontSizingContext = scaleLearningRow
              ? learningFontSizingContextFromSessionCodes(
                  sessionLearningLanguageCode: widget.targetLanguageCode,
                  sessionNativeLanguageCode: userForScriptSizing?.langNative,
                )
              : null;

          final learningMeta = dictionaryCardPrimaryScriptMeta(
            card: lc,
            languageCode: learningRaw,
            suppressScriptTexts: learningApplies,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
          );
          var learningScriptName = learningMeta.scriptName;
          var learningScriptCode = learningMeta.scriptCode;
          var learningFontSizeFromApi = learningMeta.learningFontSize;
          if (evaluation != null &&
              learningApplies &&
              evaluation.scriptHint != null) {
            final parsed = _parsedScriptLabelFromHint(evaluation.scriptHint);
            if (parsed != null && parsed.isNotEmpty) {
              learningScriptName = parsed;
              learningScriptCode = null;
              learningFontSizeFromApi = null;
            }
          }

          final nativeStyle = baseStyle.copyWith(
            color: evalPrimaryColor(nativeApplies) ?? neutral,
            fontFamily: nativeEv ? 'TengwarAnnatar' : null,
          );
          final learningStyle = baseStyle.copyWith(
            color: evalPrimaryColor(learningApplies) ??
                neutral.withValues(alpha: 0.58),
            fontFamily: learningEv ? 'TengwarAnnatar' : null,
          );

          lemmaBlocks = [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxW = constraints.maxWidth;
                  final row = Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          mainAxisSize: MainAxisSize.max,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            LanguageFlagWidget(
                              languageCode: learningRaw,
                              size: syncedFlagSize,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text.rich(
                                TextSpan(
                                  children: textSpansForSingleScriptPhrase(
                                    learningDisplayText,
                                    learningStyle,
                                    scriptName: learningScriptName,
                                    scriptCode: learningScriptCode,
                                    learningFontSizeFromApi: learningFontSizeFromApi,
                                    useTengwarFont: learningEv,
                                    applyDbScriptSizing: scaleLearningRow,
                                    learningFontSizingContext:
                                        learningRowFontSizingContext,
                                  ),
                                ),
                                textHeightBehavior:
                                    kScriptAwareRichTextHeightBehavior,
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                softWrap: false,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '·',
                          style: baseStyle.copyWith(
                            color: neutral.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            LanguageFlagWidget(
                              languageCode: languageCode,
                              size: syncedFlagSize,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text.rich(
                                TextSpan(
                                  children: textSpansForSingleScriptPhrase(
                                    nativeDisplayText,
                                    nativeStyle,
                                    useTengwarFont: nativeEv,
                                    applyDbScriptSizing: false,
                                  ),
                                ),
                                textHeightBehavior:
                                    kScriptAwareRichTextHeightBehavior,
                                textAlign: TextAlign.start,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                softWrap: false,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxW),
                      child: row,
                    ),
                  );
                },
              ),
            ),
          ];
        } else {
          final learnGrammarKey = _faceGrammarStateKey(
            faceIdentity: faceIdentity,
            languageCode: learningRaw,
            cardId: lc.id,
          );
          final showInlineLearningAudio = lc.id != 0;
          lemmaBlocks = [
            LanguageLemmaWidget(
              key: ValueKey<String>(
                'dictionary_lemma_${faceIdentity}_native_${languageCode.toLowerCase()}_${card.id}',
              ),
              card: card,
              languageCode: languageCode,
              targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
              nativeLanguageCodeForScriptSizing:
                  context.read<AuthProvider?>()?.currentUser?.langNative,
              enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
              showDescription: false,
              showExtraInfo: asymBackLemmaExtraInfo(languageCode),
              showIpa: false,
              showGender: showGender,
              showArticle: showArticle,
              centeredLayout: true,
              mutedTitle: forceMutedTitle,
              wordTitleScale: explanationWordTitleScale,
              showGrammarTags: false,
              showAudio: false,
              showGrammarBreakdownButton: false,
              lemmaAudioAutoPlay: false,
              showTitle: true,
              showTitleMetadataRow: true,
              titlePrimaryOverride: evalPrimary(nativeApplies),
              titlePrimaryColor: evalPrimaryColor(nativeApplies),
              titleSecondaryOverride: evalSecondary(nativeApplies),
              titleSecondaryColor: evalSecondaryColor(nativeApplies),
              forceSecondaryOnNewLine: evalStacked(nativeApplies),
              forceSecondaryInline: evalForceSecondaryInline(nativeApplies),
              suppressCardScriptTexts: nativeApplies,
              topLineOverride:
                  card.entryKind?.trim().toLowerCase() == 'word'
                      ? null
                      : evalTopLine(nativeApplies),
              topLineColor: evalTopLineColor(nativeApplies),
              initialExpandedGrammarItems:
                  _grammarExpandedByFaceKey[grammarStateKey],
              onGrammarExpandedItemsChanged: includeTutorialWrappers
                  ? (items) =>
                      _storeGrammarExpandedItems(grammarStateKey, items)
                  : null,
            ),
            const SizedBox(height: 6),
            LanguageLemmaWidget(
              key: ValueKey<String>(
                'dictionary_lemma_${faceIdentity}_learning_${learningRaw.toLowerCase()}_${lc.id}',
              ),
              card: lc,
              languageCode: learningRaw,
              targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
              nativeLanguageCodeForScriptSizing:
                  context.read<AuthProvider?>()?.currentUser?.langNative,
              enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
              showDescription: false,
              // No IPA/word-metadata strip under learning lemma on back (grammar breakdown follows).
              showExtraInfo: false,
              showIpa: false,
              showGender: learnShowGender,
              showArticle: learnShowArticle,
              centeredLayout: true,
              // Swapped vs native row: learning uses native's emphasis on back.
              mutedTitle: forceMutedTitle,
              wordTitleScale: explanationWordTitleScale,
              showGrammarTags: false,
              showAudio: showInlineLearningAudio,
              inlineLemmaAudioAfterTitle: showInlineLearningAudio,
              showGrammarBreakdownButton: false,
              lemmaAudioAutoPlay: false,
              onAudioUrlUpdated: widget.onLemmaAudioUrlUpdated == null
                  ? null
                  : (url) => widget.onLemmaAudioUrlUpdated!(lc.id, url),
              showTitle: true,
              showTitleMetadataRow: true,
              titlePrimaryOverride: evalPrimary(learningApplies),
              titlePrimaryColor:
                  evalPrimaryColor(learningApplies) ?? learningMutedColor,
              titleSecondaryOverride: evalSecondary(learningApplies),
              titleSecondaryColor: evalSecondaryColor(learningApplies),
              forceSecondaryOnNewLine: evalStacked(learningApplies),
              forceSecondaryInline: evalForceSecondaryInline(learningApplies),
              suppressCardScriptTexts: learningApplies,
              topLineOverride:
                  lc.entryKind?.trim().toLowerCase() == 'word'
                      ? null
                      : evalTopLine(learningApplies),
              topLineColor: evalTopLineColor(learningApplies),
              initialExpandedGrammarItems:
                  _grammarExpandedByFaceKey[learnGrammarKey],
              onGrammarExpandedItemsChanged: includeTutorialWrappers
                  ? (items) =>
                      _storeGrammarExpandedItems(learnGrammarKey, items)
                  : null,
            ),
          ];
        }
      } else {
        final applies = nativeApplies;
        final rowIsLearningOnly =
            learningNorm.isNotEmpty &&
                normalizedLanguageCode == learningNorm;
        final showInlineLearningOnlyAudio =
            rowIsLearningOnly && card.id != 0;
        lemmaBlocks = [
          LanguageLemmaWidget(
            key: ValueKey<String>(
              'dictionary_lemma_${faceIdentity}_${languageCode.toLowerCase()}_${card.id}',
            ),
            card: card,
            languageCode: languageCode,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            nativeLanguageCodeForScriptSizing:
                context.read<AuthProvider?>()?.currentUser?.langNative,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
            showDescription: false,
            showExtraInfo: rowIsLearningOnly
                ? false
                : asymBackLemmaExtraInfo(languageCode),
            showIpa: false,
            showGender: showGender,
            showArticle: showArticle,
            centeredLayout: true,
            mutedTitle: forceMutedTitle,
            wordTitleScale: explanationWordTitleScale,
            showGrammarTags: false,
            showAudio: showInlineLearningOnlyAudio,
            inlineLemmaAudioAfterTitle: showInlineLearningOnlyAudio,
            showGrammarBreakdownButton: false,
            lemmaAudioAutoPlay: false,
            onAudioUrlUpdated: widget.onLemmaAudioUrlUpdated == null
                ? null
                : (url) => widget.onLemmaAudioUrlUpdated!(card.id, url),
            showTitle: true,
            showTitleMetadataRow: true,
            titlePrimaryOverride: evalPrimary(applies),
            titlePrimaryColor: evalPrimaryColor(applies),
            titleSecondaryOverride: evalSecondary(applies),
            titleSecondaryColor: evalSecondaryColor(applies),
            forceSecondaryOnNewLine: evalStacked(applies),
            forceSecondaryInline: evalForceSecondaryInline(applies),
            suppressCardScriptTexts: applies,
            topLineOverride:
                card.entryKind?.trim().toLowerCase() == 'word'
                    ? null
                    : evalTopLine(applies),
            topLineColor: evalTopLineColor(applies),
            initialExpandedGrammarItems:
                _grammarExpandedByFaceKey[grammarStateKey],
            onGrammarExpandedItemsChanged: includeTutorialWrappers
                ? (items) =>
                    _storeGrammarExpandedItems(grammarStateKey, items)
                : null,
          ),
        ];
      }

      final explanationPhraseTopSpacing = widget.showImage ? 8.0 : 6.0;
      final explanationPhraseBottomSpacing = widget.showImage ? 8.0 : 12.0;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(height: explanationPhraseTopSpacing),
          ...lemmaBlocks,
          SizedBox(height: explanationPhraseBottomSpacing),
          _hubLearningLemmaGrammarSection(context),
          if (card.notes != null && card.notes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      HtmlEntityDecoder.decode(card.notes!),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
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
          ],
        ],
      );
    }

    if (presentationMode == DictionaryFacePresentationMode.reproduction) {
      final appliesEvaluationRepro = langMatchesEval(normalizedLanguageCode);
      final evaluationPrimaryTextRepro = evalPrimary(appliesEvaluationRepro);
      final evaluationPrimaryColorRepro =
          evalPrimaryColor(appliesEvaluationRepro);
      final evaluationSecondaryTextRepro =
          evalSecondary(appliesEvaluationRepro);
      final evaluationSecondaryColorRepro =
          evalSecondaryColor(appliesEvaluationRepro);
      final evaluationStackedRepro = evalStacked(appliesEvaluationRepro);
      final showNativeDefinitionForWord =
          card.entryKind?.trim().toLowerCase() == 'word';

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LanguageLemmaWidget(
            key: ValueKey<String>(
              'dictionary_lemma_repro_${faceIdentity}_${languageCode.toLowerCase()}_${card.id}',
            ),
            card: card,
            languageCode: languageCode,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            nativeLanguageCodeForScriptSizing:
                context.read<AuthProvider?>()?.currentUser?.langNative,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
            showDescription: showNativeDefinitionForWord,
            showExampleSentence: false,
            showExtraInfo: false,
            showIpa: false,
            showGender: showGender,
            showArticle: showArticle,
            centeredLayout: true,
            mutedTitle: forceMutedTitle,
            showGrammarTags: false,
            showAudio: false,
            showGrammarBreakdownButton: !widget.useHubScrollableFaces,
            lemmaAudioAutoPlay: false,
            showTitle: true,
            showTitleMetadataRow: true,
            descriptionTopSpacing: 6,
            titlePrimaryOverride: evaluationPrimaryTextRepro,
            titlePrimaryColor: evaluationPrimaryColorRepro,
            titleSecondaryOverride: evaluationSecondaryTextRepro,
            titleSecondaryColor: evaluationSecondaryColorRepro,
            forceSecondaryOnNewLine: evaluationStackedRepro,
            forceSecondaryInline:
                evalForceSecondaryInline(appliesEvaluationRepro),
            suppressCardScriptTexts: appliesEvaluationRepro,
            topLineOverride: evalTopLine(appliesEvaluationRepro),
            topLineColor: evalTopLineColor(appliesEvaluationRepro),
            initialExpandedGrammarItems:
                _grammarExpandedByFaceKey[grammarStateKey],
            onGrammarExpandedItemsChanged: includeTutorialWrappers
                ? (items) =>
                    _storeGrammarExpandedItems(grammarStateKey, items)
                : null,
          ),
          if (faceIdentity != 'back' && card.grammarTags.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildGrammarTagsRow(
              context,
              grammarTags: card.grammarTags,
              learningLanguageCode: languageCode,
            ),
          ],
          if (card.notes != null && card.notes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      HtmlEntityDecoder.decode(card.notes!),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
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
          ],
        ],
      );
    }

    final appliesEvaluation = langMatchesEval(normalizedLanguageCode);
    final evaluationPrimaryText = evalPrimary(appliesEvaluation);
    final evaluationPrimaryColor = evalPrimaryColor(appliesEvaluation);
    final evaluationSecondaryText = evalSecondary(appliesEvaluation);
    final evaluationSecondaryColor = evalSecondaryColor(appliesEvaluation);
    final evaluationStacked = evalStacked(appliesEvaluation);

    final immersionRichLemma =
        presentationMode == DictionaryFacePresentationMode.immersion;
    final showIpaAndAudioOnFace = immersionRichLemma;
    final showInlineImmersionAudio = immersionRichLemma && card.id != 0;
    final showAudioOnImmersion =
        showInlineImmersionAudio ||
            (showIpaAndAudioOnFace && !widget.showImage);
    /// One-shot autoplay:
    /// - default stacks: front immersion face
    /// - testing stack: back immersion face (so tap-to-flip can autoplay there)
    final shouldAutoPlayOnThisFace = widget.flashcardFacePair.isTestingStack
        ? faceIdentity == 'back'
        : faceIdentity == 'front';
    final lemmaAudioAutoPlayOnFace =
        immersionRichLemma &&
            lemmaAudioAutoPlay &&
            includeTutorialWrappers &&
            shouldAutoPlayOnThisFace;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LanguageLemmaWidget(
            key: ValueKey<String>(
              'dictionary_lemma_${faceIdentity}_${languageCode.toLowerCase()}_${card.id}',
            ),
            card: card,
            languageCode: languageCode,
            targetLanguageCodeForScriptFilter: widget.targetLanguageCode,
            nativeLanguageCodeForScriptSizing:
                context.read<AuthProvider?>()?.currentUser?.langNative,
            enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
            showDescription: widget.showDescription,
            showExtraInfo: widget.showExtraInfo,
            showIpa: showIpaAndAudioOnFace,
            showGender: showGender,
            showArticle: showArticle,
            centeredLayout: true,
            mutedTitle: forceMutedTitle,
            showGrammarTags: false,
            showAudio: showAudioOnImmersion,
            inlineLemmaAudioAfterTitle: showInlineImmersionAudio,
            showGrammarBreakdownButton: !widget.useHubScrollableFaces,
            lemmaAudioAutoPlay: lemmaAudioAutoPlayOnFace,
            onAudioUrlUpdated: widget.onLemmaAudioUrlUpdated == null
                ? null
                : (url) => widget.onLemmaAudioUrlUpdated!(card.id, url),
            showTitle: true,
            showTitleMetadataRow: true,
            titlePrimaryOverride: evaluationPrimaryText,
            titlePrimaryColor: evaluationPrimaryColor,
            titleSecondaryOverride: evaluationSecondaryText,
            titleSecondaryColor: evaluationSecondaryColor,
            forceSecondaryOnNewLine: evaluationStacked,
            forceSecondaryInline: evalForceSecondaryInline(appliesEvaluation),
            suppressCardScriptTexts: appliesEvaluation,
            topLineOverride: evalTopLine(appliesEvaluation),
            topLineColor: evalTopLineColor(appliesEvaluation),
            initialExpandedGrammarItems:
                _grammarExpandedByFaceKey[grammarStateKey],
            onGrammarExpandedItemsChanged: includeTutorialWrappers
                ? (items) => _storeGrammarExpandedItems(grammarStateKey, items)
                : null,
          ),
          if (immersionRichLemma && card.grammarTags.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildGrammarTagsRow(
              context,
              grammarTags: card.grammarTags,
              learningLanguageCode: languageCode,
            ),
          ],
          if (card.notes != null && card.notes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      HtmlEntityDecoder.decode(card.notes!),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontStyle: FontStyle.italic,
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
          ],
        ],
    );
  }

  Widget _buildPlaceholderSection(
    BuildContext context, {
    required String languageCode,
    required int conceptId,
  }) {
    final stateKey = _missingLemmaStateKey(
      conceptId: conceptId,
      languageCode: languageCode,
    );
    final isGenerating = _generatingMissingLemmaKeys.contains(stateKey);
    return MissingLemmaRow(
      languageCode: languageCode,
      centeredLayout: true,
      showGenerateButton: widget.onGenerateMissingLemma != null,
      isGenerating: isGenerating,
      onGeneratePressed: widget.onGenerateMissingLemma == null
          ? null
          : () => _onGenerateMissingLemma(
                conceptId: conceptId,
                languageCode: languageCode,
              ),
    );
  }

  Future<void> _onGenerateMissingLemma({
    required int conceptId,
    required String languageCode,
  }) async {
    final callback = widget.onGenerateMissingLemma;
    if (callback == null) return;
    final stateKey = _missingLemmaStateKey(
      conceptId: conceptId,
      languageCode: languageCode,
    );
    if (_generatingMissingLemmaKeys.contains(stateKey)) return;
    _setMissingLemmaGeneration(stateKey, isGenerating: true);
    try {
      await callback(conceptId, languageCode);
      if (!mounted) return;
      _markAwaitingAutoGrammarForConcept(conceptId);
    } finally {
      if (!mounted) return;
      _setMissingLemmaGeneration(stateKey, isGenerating: false);
    }
  }
}
