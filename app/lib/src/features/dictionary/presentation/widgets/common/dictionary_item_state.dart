part of 'dictionary_item.dart';

class _DictionaryItemWidgetState extends State<DictionaryItemWidget>
    with SingleTickerProviderStateMixin {
  /// Asymmetric back: show-more / collapse strip (icon 20 + vertical padding).
  static const double _kAsymExpandStripHeight = 26.0;

  /// Back content taller than front by more than this → show expand chrome.
  static const double _kAsymExpandChromeOverflowThreshold = 0.5;

  /// Back image [AspectRatio] is width÷height; never above this (shallow strip cap).
  static const double _kAsymBackImageAspectMax = 2;

  bool _showActionOverlay = false;
  late final AnimationController _flipController;
  double _cardWidth = 1;
  final Map<String, List<GrammarBreakdownItem>?> _grammarExpandedByFaceKey = {};
  final Set<String> _generatingMissingLemmaKeys = <String>{};
  final Set<int> _awaitingAutoGrammarConceptIds = <int>{};
  bool _isDraggingHorizontally = false;
  double _lastTapTargetAngle = 0;
  final GlobalKey _asymBackMeasureKey = GlobalKey();
  final GlobalKey _asymBackRestMeasureKey = GlobalKey();
  final GlobalKey _asymFrontMeasureKey = GlobalKey();
  final GlobalKey _asymFrontRestMeasureKey = GlobalKey();
  double? _asymFrontIntrinsicHeight;
  double? _asymFrontRestIntrinsicHeight;
  double? _asymBackIntrinsicHeight;
  bool _asymCardExpanded = false;

  /// Back image width/height; chosen so image + text fits [front] height when possible, capped at
  /// [_kAsymBackImageAspectMax].
  double? _asymComputedBackAspectRatio;

  /// Sticky expand-chrome flag so a 0.5px overflow around the latch height cannot
  /// show/hide the footer (and jump the lemma text) every frame.
  bool _asymExpandChromeLatched = false;

  /// Sticky inline vs stacked bilingual titles; avoids wrapping oscillation on
  /// sentence cards when measured width sits on the threshold.
  bool _explanationBilingualInlineLatched = false;

  /// Last hub display height; keeps lesson cards from expanding to [parentMaxH]
  /// while off-screen faces remeasure after a phase change.
  double? _latchedHubDisplayHeight;

  bool _asymMeasurePostFramePending = false;
  int _asymMeasureRetries = 0;
  static const int _kAsymMeasureMaxRetries = 8;

  /// Tracks [_isBackFaceVisibleForAngle] for edge-triggered IME dismissal + callbacks.
  bool _reportedPhysicalBackFaceVisible = false;

  /// Survives flip (back subtree is not kept when showing front). Cleared when API embeds breakdown on the learning card.
  GrammarBreakdownResult? _optimisticLearningGrammarBreakdown;

  /// Stable concept-level chrome (image, topics); not refreshed when only lemmas change.
  late DictionaryConceptChrome _latchedChrome;
  static const double _halfTurnRadians = math.pi;
  static const double _fullTurnRadians = 2 * math.pi;
  // >1.0 means less drag distance needed to rotate the same amount.
  static const double _swipeSensitivity = 2;

  bool get _longPressEnabled =>
      widget.showLongPressActions &&
      widget.showImage &&
      widget.item.conceptId != 0;

  double get _rotationAngle => _flipController.value;

  void _mutateDictionaryItemState(VoidCallback fn) => setState(fn);

  void _latchConceptChrome({bool force = false}) {
    final fresh = DictionaryConceptChrome.fromItem(widget.item);
    if (force) {
      _latchedChrome = fresh;
      return;
    }
    // Keep local image stable during lemma-only refresh (null incoming);
    // adopt a new cache-busted URL when the API sends one.
    _latchedChrome = DictionaryConceptChrome(
      conceptId: _latchedChrome.conceptId,
      userId: _latchedChrome.userId ?? fresh.userId,
      imageAssetPath: PairedDictionaryItem.preferIncomingImageUrl(
        _latchedChrome.imageAssetPath,
        fresh.imageAssetPath,
      ),
      conceptTerm: fresh.conceptTerm ?? _latchedChrome.conceptTerm,
      conceptDescription:
          fresh.conceptDescription ?? _latchedChrome.conceptDescription,
      conceptAttribution: fresh.conceptAttribution,
      photoCreatedAt: fresh.photoCreatedAt,
      topics: fresh.topics.isNotEmpty ? fresh.topics : _latchedChrome.topics,
    );
  }

  @override
  void initState() {
    super.initState();
    _latchedChrome = DictionaryConceptChrome.fromItem(widget.item);
    _flipController = AnimationController.unbounded(
      vsync: this,
      value: 0,
      duration: const Duration(milliseconds: 260),
    )..addListener(_onFlipAngleTick);
  }

  @override
  void didUpdateWidget(covariant DictionaryItemWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.conceptId != widget.item.conceptId &&
        _showActionOverlay) {
      _showActionOverlay = false;
    }
    if (oldWidget.item.conceptId != widget.item.conceptId) {
      _latchConceptChrome(force: true);
      _flipController.value = 0;
      _lastTapTargetAngle = 0;
      _reportedPhysicalBackFaceVisible = false;
      _grammarExpandedByFaceKey.clear();
      _asymFrontIntrinsicHeight = null;
      _asymFrontRestIntrinsicHeight = null;
      _asymBackIntrinsicHeight = null;
      _asymCardExpanded = false;
      _asymComputedBackAspectRatio = null;
      _asymExpandChromeLatched = false;
      _explanationBilingualInlineLatched = false;
      _asymMeasureRetries = 0;
      _optimisticLearningGrammarBreakdown = null;
      _awaitingAutoGrammarConceptIds.clear();
      final cb = widget.onPhysicalBackFaceVisibleChanged;
      if (cb != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          cb(false);
        });
      }
    } else {
      _latchConceptChrome();
    }
    if (oldWidget.flashcardFacePair.frontMode !=
            widget.flashcardFacePair.frontMode ||
        oldWidget.flashcardFacePair.backMode !=
            widget.flashcardFacePair.backMode) {
      _flipController.value = 0;
      _lastTapTargetAngle = 0;
      _reportedPhysicalBackFaceVisible = false;
      final cb = widget.onPhysicalBackFaceVisibleChanged;
      if (cb != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          cb(false);
        });
      }
    }
    if (oldWidget.flashcardFacePair.frontMode !=
            widget.flashcardFacePair.frontMode ||
        oldWidget.useHubScrollableFaces != widget.useHubScrollableFaces) {
      _asymFrontIntrinsicHeight = null;
      _asymFrontRestIntrinsicHeight = null;
      _asymCardExpanded = false;
    }
    if (oldWidget.flashcardFacePair.frontMode !=
            widget.flashcardFacePair.frontMode ||
        oldWidget.flashcardFacePair.backMode !=
            widget.flashcardFacePair.backMode ||
        oldWidget.useHubScrollableFaces != widget.useHubScrollableFaces) {
      _asymBackIntrinsicHeight = null;
      _asymComputedBackAspectRatio = null;
      _asymExpandChromeLatched = false;
      _explanationBilingualInlineLatched = false;
      if (oldWidget.flashcardFacePair.frontMode !=
          widget.flashcardFacePair.frontMode) {
        _asymCardExpanded = false;
      }
      if (widget.dismissKeyboardOnInteraction &&
          widget.useHubScrollableFaces &&
          widget.flashcardFacePair.useExplanationBackLayout &&
          oldWidget.flashcardFacePair.backMode !=
              DictionaryFacePresentationMode.explanation) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _scheduleAsymmetricMeasure();
        });
      }
    }
    if (_optimisticLearningGrammarBreakdown != null) {
      final user = context.read<AuthProvider?>()?.currentUser;
      final lc = widget.item.learningLemmaForGrammarBreakdown(
        userLangLearning: user?.langLearning,
        userLangNative: user?.langNative,
        targetLanguageCodeFallback: widget.targetLanguageCode,
      );
      final gb = lc?.grammarBreakdown;
      if (gb != null && gb.breakdown.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _optimisticLearningGrammarBreakdown = null;
            _awaitingAutoGrammarConceptIds.remove(widget.item.conceptId);
          });
        });
      }
    }
    if (oldWidget.item != widget.item ||
        oldWidget.showImage != widget.showImage ||
        oldWidget.showConceptInfo != widget.showConceptInfo ||
        oldWidget.showDescription != widget.showDescription ||
        oldWidget.showExtraInfo != widget.showExtraInfo ||
        oldWidget.showLongPressActions != widget.showLongPressActions ||
        oldWidget.sourceLanguageCode != widget.sourceLanguageCode ||
        oldWidget.targetLanguageCode != widget.targetLanguageCode ||
        oldWidget.useHubScrollableFaces != widget.useHubScrollableFaces ||
        oldWidget.flashcardFacePair.frontMode !=
            widget.flashcardFacePair.frontMode ||
        oldWidget.flashcardFacePair.backMode !=
            widget.flashcardFacePair.backMode ||
        !mapEquals(oldWidget.languageVisibility, widget.languageVisibility) ||
        !listEquals(oldWidget.languagesToShow, widget.languagesToShow)) {
      // Face heights are now equalized by layout each frame.
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frontLanguageCode = _resolveFaceLanguageCode(isFront: true);
    final backLanguageCode = _resolveFaceLanguageCode(isFront: false);
    final frontPresentation = widget.flashcardFacePair.frontMode;
    final backPresentation = widget.flashcardFacePair.backMode;
    final visibleFrontFace = _buildCardFace(
      context,
      languageCode: frontLanguageCode,
      isFrontFace: true,
      presentationMode: frontPresentation,
      includeTutorialWrappers: true,
    );
    final visibleBackFace = _buildCardFace(
      context,
      languageCode: backLanguageCode,
      isFrontFace: false,
      presentationMode: backPresentation,
      includeTutorialWrappers: true,
      includeAsymmetricExpandFooter: widget.useHubScrollableFaces &&
          widget.flashcardFacePair.useExplanationBackLayout,
    );
    // Hidden sizing faces must not include tutorial wrappers/GlobalKeys.
    final sizingFrontFace = _buildCardFace(
      context,
      languageCode: frontLanguageCode,
      isFrontFace: true,
      presentationMode: frontPresentation,
      includeTutorialWrappers: false,
    );
    final sizingBackFace = _buildCardFace(
      context,
      languageCode: backLanguageCode,
      isFrontFace: false,
      presentationMode: backPresentation,
      includeTutorialWrappers: false,
    );
    final sizingBackRestFace = _buildCardFace(
      context,
      languageCode: backLanguageCode,
      isFrontFace: false,
      presentationMode: backPresentation,
      includeTutorialWrappers: false,
      asymBackMeasureRestOnly: true,
    );
    final sizingFrontRestFace = _buildCardFace(
      context,
      languageCode: frontLanguageCode,
      isFrontFace: true,
      presentationMode: frontPresentation,
      includeTutorialWrappers: false,
      asymFrontMeasureRestOnly: true,
    );
    final cardContent = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
          _cardWidth = constraints.maxWidth;
        }
        if (widget.useHubScrollableFaces) {
          _scheduleAsymmetricMeasure();
        }
        // Keep logic unbounded for taps/swipes, but render with a wrapped angle
        // to avoid transform precision drift after many turns.
        final angle = _normalizedSignedAngle(_rotationAngle);
        final sideTilt = 0.01 * math.sin(angle);
        final isBackVisible = _isBackFaceVisibleForAngle(_rotationAngle);
        final layoutWidth = constraints.maxWidth;
        final horizontalInset = dictionaryCardHorizontalInset(
          flipAngleRadians: angle,
        );

        Widget widthAlignedFace(Widget face) {
          return dictionaryCardFixedWidthContent(
            layoutWidth: layoutWidth,
            child: face,
          );
        }

        final includeHiddenSizingFaces = widget.prelayoutHiddenSizingFaces;
        final hubHForClamp = _hubCardFixedHeight();
        final parentMaxH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : double.infinity;
        // When the parent already caps height (lesson [Expanded] region), clamp
        // immediately so the first frame before asymmetric measure cannot overflow.
        double? displayHubH;
        if (widget.useHubScrollableFaces) {
          if (widget.freezeHubDisplayHeight &&
              widget.dismissKeyboardOnInteraction &&
              _latchedHubDisplayHeight != null &&
              _latchedHubDisplayHeight! > 0) {
            final onBackFace = _isBackFaceVisibleForAngle(_rotationAngle);
            final expandedBackH = _asymCardExpanded && onBackFace
                ? _expandedExplanationBackShellHeight()
                : null;
            if (expandedBackH != null && expandedBackH > 0) {
              displayHubH = parentMaxH.isFinite
                  ? math.min(expandedBackH, parentMaxH)
                  : expandedBackH;
            } else {
              displayHubH = parentMaxH.isFinite
                  ? math.min(_latchedHubDisplayHeight!, parentMaxH)
                  : _latchedHubDisplayHeight;
            }
          } else if (hubHForClamp != null && hubHForClamp > 0) {
            var nextH = parentMaxH.isFinite
                ? math.min(hubHForClamp, parentMaxH)
                : hubHForClamp;
            // Lesson cards: hold height across input→evaluation so remeasure does not
            // shrink the shell before evaluation content appears.
            if (widget.dismissKeyboardOnInteraction &&
                _latchedHubDisplayHeight != null &&
                _latchedHubDisplayHeight! > 0) {
              nextH = math.max(nextH, _latchedHubDisplayHeight!);
              if (parentMaxH.isFinite) {
                nextH = math.min(nextH, parentMaxH);
              }
            }
            displayHubH = nextH;
            _latchedHubDisplayHeight = _latchedHubDisplayHeight == null
                ? displayHubH
                : math.max(_latchedHubDisplayHeight!, displayHubH);
          } else if (_latchedHubDisplayHeight != null &&
              _latchedHubDisplayHeight! > 0) {
            displayHubH = parentMaxH.isFinite
                ? math.min(_latchedHubDisplayHeight!, parentMaxH)
                : _latchedHubDisplayHeight;
          }
          // Do not fall back to [parentMaxH]: lesson cards live in an [Expanded]
          // region, and stretching the shell to leftover height blocks flip taps.
        }

        final skipHubIntrinsicFlipSizing = widget.useHubScrollableFaces &&
            includeHiddenSizingFaces &&
            hubHForClamp != null &&
            hubHForClamp > 0 &&
            parentMaxH.isFinite &&
            displayHubH != null &&
            displayHubH < hubHForClamp - 0.5;

        final flipStack = Stack(
          alignment: Alignment.topCenter,
          children: [
            if (!widget.useHubScrollableFaces && includeHiddenSizingFaces) ...[
              Offstage(
                child: widthAlignedFace(sizingFrontFace),
              ),
              Offstage(
                child: widthAlignedFace(sizingBackFace),
              ),
            ] else if (widget.useHubScrollableFaces &&
                includeHiddenSizingFaces &&
                !skipHubIntrinsicFlipSizing)
              Offstage(
                child: widthAlignedFace(sizingFrontFace),
              ),
            isBackVisible
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    // Must match [dictionaryCardInteractionShell]: the outer
                    // perspective transform ignores hit tests, so this un-mirror
                    // must too or left/right overlay actions swap on the back.
                    transformHitTests: false,
                    child: widthAlignedFace(visibleBackFace),
                  )
                : widthAlignedFace(visibleFrontFace),
          ],
        );

        final contentWidth = dictionaryCardContentWidth(layoutWidth);
        Widget decorated = SizedBox(
          width: contentWidth,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: dictionaryCardBoxShadow(flipAngleRadians: angle),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: flipStack,
            ),
          ),
        );

        if (widget.useHubScrollableFaces &&
            displayHubH != null &&
            displayHubH > 0) {
          final Widget heightChild =
              SizedBox(height: displayHubH, child: decorated);
          if (widget.hubSnapCardHeight) {
            decorated = AnimatedSize(
              duration: Duration(
                milliseconds: _asymCardExpanded
                    ? 320
                    : (widget.dismissKeyboardOnInteraction ? 220 : 320),
              ),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              child: heightChild,
            );
          } else {
            decorated = heightChild;
          }
        }

        final transformChild = dictionaryCardInteractionShell(
          layoutWidth: layoutWidth,
          horizontalInset: horizontalInset,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0017)
            ..rotateY(angle)
            ..rotateZ(sideTilt)
            // ignore: deprecated_member_use
            ..scale(_isDraggingHorizontally ? 0.992 : 1.0),
          card: decorated,
        );

        if (!widget.useHubScrollableFaces) {
          return transformChild;
        }

        final boundedTransformChild = parentMaxH.isFinite && parentMaxH > 0
            ? SizedBox(
                height: parentMaxH,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: transformChild,
                ),
              )
            : transformChild;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRect(
              clipBehavior: Clip.hardEdge,
              child: CustomSingleChildLayout(
                delegate: _DictionaryZeroHeightMeasureDelegate(),
                child: KeyedSubtree(
                  key: _asymFrontMeasureKey,
                  child: widthAlignedFace(sizingFrontFace),
                ),
              ),
            ),
            if (widget.showImage)
              ClipRect(
                clipBehavior: Clip.hardEdge,
                child: CustomSingleChildLayout(
                  delegate: _DictionaryZeroHeightMeasureDelegate(),
                  child: KeyedSubtree(
                    key: _asymFrontRestMeasureKey,
                    child: widthAlignedFace(sizingFrontRestFace),
                  ),
                ),
              ),
            ClipRect(
              clipBehavior: Clip.hardEdge,
              child: CustomSingleChildLayout(
                delegate: _DictionaryZeroHeightMeasureDelegate(),
                child: KeyedSubtree(
                  key: _asymBackMeasureKey,
                  child: widthAlignedFace(sizingBackFace),
                ),
              ),
            ),
            if (widget.showImage)
              ClipRect(
                clipBehavior: Clip.hardEdge,
                child: CustomSingleChildLayout(
                  delegate: _DictionaryZeroHeightMeasureDelegate(),
                  child: KeyedSubtree(
                    key: _asymBackRestMeasureKey,
                    child: widthAlignedFace(sizingBackRestFace),
                  ),
                ),
              ),
            boundedTransformChild,
          ],
        );
      },
    );

    final wrappedCard = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        _hideActionOverlay();
        if (widget.onTap != null) {
          widget.onTap?.call();
          return;
        }
        final tapX = details.localPosition.dx;
        final isLeftHalf = tapX <= (_cardWidth / 2);
        _flipByOneFace(turnLeft: isLeftHalf);
      },
      onLongPress:
          _longPressEnabled && !_showActionOverlay ? _onLongPress : null,
      onHorizontalDragStart:
          widget.enableHorizontalFlipDrag ? _onHorizontalDragStart : null,
      onHorizontalDragUpdate:
          widget.enableHorizontalFlipDrag ? _onHorizontalDragUpdate : null,
      onHorizontalDragEnd:
          widget.enableHorizontalFlipDrag ? _onHorizontalDragEnd : null,
      onHorizontalDragCancel:
          widget.enableHorizontalFlipDrag ? _onHorizontalDragCancel : null,
      child: cardContent,
    );

    final result = widget.tutorialCardKey != null
        ? RepaintBoundary(key: widget.tutorialCardKey, child: wrappedCard)
        : wrappedCard;

    final verticalGutter = widget.cardOuterPaddingOverride ??
        (widget.dismissKeyboardOnInteraction
            ? const EdgeInsets.fromLTRB(0, 2, 0, 10)
            : kDictionaryCardVerticalGutter);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        0,
        verticalGutter.top,
        0,
        verticalGutter.bottom,
      ),
      child: result,
    );
  }
}
