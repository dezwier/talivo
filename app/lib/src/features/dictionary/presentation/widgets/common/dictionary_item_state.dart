part of 'dictionary_item.dart';

/// Lays out child with full width but reports zero height to parent (for off-screen measurement).
class _DictionaryZeroHeightMeasureDelegate extends SingleChildLayoutDelegate {
  @override
  Size getSize(BoxConstraints constraints) => Size(constraints.maxWidth, 0);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints;

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset.zero;

  @override
  bool shouldRelayout(covariant SingleChildLayoutDelegate oldDelegate) => false;
}

class _DictionaryItemWidgetState extends State<DictionaryItemWidget>
    with SingleTickerProviderStateMixin {
  // Adjust this to control how much of the image height is faded at bottom.
  static const double _imageBottomFadePortion = 0.1;
  static const List<double> _imageBottomFadeStopFactors = [
    0.0,
    0.10,
    0.2333,
    0.3667,
    0.50,
    0.6333,
    0.7667,
    0.88,
    0.9667,
    1.0,
  ];

  /// Asymmetric back: bottom strip (Show more / collapse) is overlaid; padding keeps scroll content clear.
  static const double _kAsymExpandStripHeight = 18.0;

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
  double? _asymFrontIntrinsicHeight;
  double? _asymBackIntrinsicHeight;
  bool _asymCardExpanded = false;

  /// Back image width/height; chosen so image + text fits [front] height when possible, capped at
  /// [_kAsymBackImageAspectMax].
  double? _asymComputedBackAspectRatio;

  bool _asymMeasurePostFramePending = false;

  /// Tracks [_isBackFaceVisibleForAngle] for edge-triggered IME dismissal + callbacks.
  bool _reportedPhysicalBackFaceVisible = false;

  /// Survives flip (back subtree is not kept when showing front). Cleared when API embeds breakdown on the learning card.
  GrammarBreakdownResult? _optimisticLearningGrammarBreakdown;
  static const double _halfTurnRadians = math.pi;
  static const double _fullTurnRadians = 2 * math.pi;
  // >1.0 means less drag distance needed to rotate the same amount.
  static const double _swipeSensitivity = 2;

  bool get _longPressEnabled =>
      widget.showLongPressActions &&
      widget.showImage &&
      widget.item.conceptId != 0;

  double get _rotationAngle => _flipController.value;

  void _tearDownKeyboardConnection() {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    SystemChannels.textInput.invokeMethod('TextInput.hide');
  }

  /// True when the Y rotation shows the physical back face (input lives on front).
  bool _isBackFaceVisibleForAngle(double rawAngle) {
    final angle = _normalizedSignedAngle(rawAngle);
    final normalizedAngle = _normalizedAngle(angle);
    return normalizedAngle > (math.pi / 2) &&
        normalizedAngle < (3 * math.pi / 2);
  }

  void _reportPhysicalBackFaceVisibleEdges(double rawAngle) {
    final visibleNow = _isBackFaceVisibleForAngle(rawAngle);
    if (visibleNow == _reportedPhysicalBackFaceVisible) return;
    final wasVisible = _reportedPhysicalBackFaceVisible;
    _reportedPhysicalBackFaceVisible = visibleNow;

    if (widget.dismissKeyboardOnInteraction && visibleNow && !wasVisible) {
      _tearDownKeyboardConnection();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        SystemChannels.textInput.invokeMethod('TextInput.hide');
      });
    }

    final cb = widget.onPhysicalBackFaceVisibleChanged;
    if (cb != null) {
      final arg = visibleNow;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        cb(arg);
      });
    }
  }

  void _onFlipAngleTick() {
    if (!mounted) return;
    _reportPhysicalBackFaceVisibleEdges(_rotationAngle);
    setState(() {});
  }

  void _onLongPress() {
    if (!_longPressEnabled || _showActionOverlay) return;
    HapticFeedback.mediumImpact();
    setState(() => _showActionOverlay = true);
  }

  void _hideActionOverlay() {
    if (!_showActionOverlay) return;
    setState(() => _showActionOverlay = false);
  }

  void _onEditActionTap() {
    if (widget.editEnabled) {
      _hideActionOverlay();
      widget.onEditPressed();
    }
  }

  Future<void> _onLearnActionTap(BuildContext anchorContext) async {
    if (widget.learnEnabled) {
      final blockedMessage = await widget.onLearnBlockedMessage?.call();
      if (!mounted) return;
      if (blockedMessage != null && blockedMessage.trim().isNotEmpty) {
        _showNeutralTooltipAbove(anchorContext, blockedMessage.trim());
        return;
      }
      _hideActionOverlay();
      widget.onLearnPressed();
    }
  }

  void _onReportActionTap() {
    if (widget.reportEnabled) {
      _hideActionOverlay();
      widget.onReportPressed();
    }
  }

  /// Small neutral bubble above [anchorContext]'s render box (used for disabled hints).
  void _showNeutralTooltipAbove(
    BuildContext anchorContext,
    String message, {
    Duration duration = const Duration(seconds: 2),
  }) {
    if (!mounted || message.isEmpty) return;
    final overlay = Overlay.maybeOf(anchorContext, rootOverlay: true);
    if (overlay == null) return;
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;

    final theme = Theme.of(anchorContext);
    final mq = MediaQuery.of(anchorContext);
    final screenW = mq.size.width;
    final maxBubbleW = screenW * 0.85;
    const horizontalPad = 12.0;
    const verticalPad = 8.0;
    final textStyle = theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
        ) ??
        TextStyle(color: theme.colorScheme.onSurface);

    final textPainter = TextPainter(
      text: TextSpan(text: message, style: textStyle),
      textDirection: Directionality.of(anchorContext),
      maxLines: 8,
    )..layout(maxWidth: maxBubbleW - horizontalPad * 2);

    final bubbleW =
        (textPainter.width + horizontalPad * 2).clamp(0.0, maxBubbleW);
    final bubbleH = textPainter.height + verticalPad * 2;

    final pos = box.localToGlobal(Offset.zero);
    final size = box.size;
    final left = (pos.dx + size.width / 2 - bubbleW / 2)
        .clamp(8.0, screenW - bubbleW - 8.0);
    const gap = 8.0;
    var top = pos.dy - bubbleH - gap;
    final minTop = mq.padding.top + 8.0;
    if (top < minTop) {
      top = pos.dy + size.height + gap;
    }

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: bubbleW,
            child: Material(
              color: theme.colorScheme.surfaceContainerHighest,
              elevation: 3,
              shadowColor: Colors.black.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPad,
                  vertical: verticalPad,
                ),
                child: Text(
                  message,
                  style: textStyle,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    overlay.insert(entry);
    Future.delayed(duration, () {
      if (entry.mounted) {
        entry.remove();
      }
    });
  }

  @override
  void initState() {
    super.initState();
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
      _flipController.value = 0;
      _lastTapTargetAngle = 0;
      _reportedPhysicalBackFaceVisible = false;
      _grammarExpandedByFaceKey.clear();
      _asymFrontIntrinsicHeight = null;
      _asymBackIntrinsicHeight = null;
      _asymCardExpanded = false;
      _asymComputedBackAspectRatio = null;
      _optimisticLearningGrammarBreakdown = null;
      _awaitingAutoGrammarConceptIds.clear();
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
        oldWidget.flashcardFacePair.backMode !=
            widget.flashcardFacePair.backMode ||
        oldWidget.useHubScrollableFaces != widget.useHubScrollableFaces) {
      _asymFrontIntrinsicHeight = null;
      _asymBackIntrinsicHeight = null;
      _asymCardExpanded = false;
      _asymComputedBackAspectRatio = null;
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

  void _onOptimisticGrammarBreakdownGenerated(
    GrammarBreakdownResult result,
  ) {
    setState(() {
      _optimisticLearningGrammarBreakdown = result;
      _asymCardExpanded = false;
    });
  }

  void _springSnapTo(
    double targetAngle, {
    double initialAngularVelocity = 0,
  }) {
    // Softer spring: slower flip for tap, swipe release, and cancel (was ~700ms).
    final spring = SpringDescription(
      mass: 1.5,
      stiffness: 100,
      damping: 12,
    );
    final simulation = SpringSimulation(
      spring,
      _rotationAngle,
      targetAngle,
      initialAngularVelocity,
    );
    _flipController.animateWith(simulation);
  }

  void _onHorizontalDragStart(DragStartDetails details) {
    _flipController.stop();
    _lastTapTargetAngle =
        (_rotationAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    _isDraggingHorizontally = true;
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    final width = _cardWidth <= 0 ? 1 : _cardWidth;
    final dx = details.primaryDelta ?? 0;
    if (dx == 0) return;
    // Unbounded: keep rotating as long as the user keeps swiping.
    final deltaAngle = -((dx / width) * _swipeSensitivity) * _halfTurnRadians;
    _flipController.value = _rotationAngle + deltaAngle;
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    _isDraggingHorizontally = false;
    final width = _cardWidth <= 0 ? 1 : _cardWidth;
    final vx = details.velocity.pixelsPerSecond.dx;
    final flingAngleOffset = vx.abs() > 700 ? (-(vx / width) * 0.18) : 0.0;
    final projected = _rotationAngle + flingAngleOffset;
    final target =
        (projected / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    _lastTapTargetAngle = target;
    const flingScale = 0.52;
    final initialAngularVelocity =
        -((vx / width) * _swipeSensitivity) * _halfTurnRadians * flingScale;
    _springSnapTo(
      target,
      initialAngularVelocity: initialAngularVelocity,
    );
  }

  void _onHorizontalDragCancel() {
    _isDraggingHorizontally = false;
    final target =
        (_rotationAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    _lastTapTargetAngle = target;
    _springSnapTo(target);
  }

  String _faceGrammarStateKey({
    required String faceIdentity,
    required String languageCode,
    required int cardId,
  }) {
    return '${faceIdentity}_${languageCode.toLowerCase()}_$cardId';
  }

  void _storeGrammarExpandedItems(
    String stateKey,
    List<GrammarBreakdownItem>? items,
  ) {
    final previous = _grammarExpandedByFaceKey[stateKey];
    final next = (items == null || items.isEmpty) ? null : items;
    final unchanged = next == null
        ? previous == null
        : previous != null && listEquals(previous, next);
    if (unchanged) return;
    setState(() {
      if (next == null) {
        _grammarExpandedByFaceKey.remove(stateKey);
      } else {
        _grammarExpandedByFaceKey[stateKey] = next;
      }
    });
  }

  String _missingLemmaStateKey({
    required int conceptId,
    required String languageCode,
  }) {
    return '${conceptId}_${languageCode.toLowerCase()}';
  }

  void _setMissingLemmaGeneration(
    String stateKey, {
    required bool isGenerating,
  }) {
    setState(() {
      if (isGenerating) {
        _generatingMissingLemmaKeys.add(stateKey);
      } else {
        _generatingMissingLemmaKeys.remove(stateKey);
      }
    });
  }

  void _markAwaitingAutoGrammarForConcept(int conceptId) {
    if (!mounted) return;
    setState(() => _awaitingAutoGrammarConceptIds.add(conceptId));
    Future<void>.delayed(const Duration(seconds: 12), () {
      if (!mounted) return;
      if (_awaitingAutoGrammarConceptIds.contains(conceptId)) {
        setState(() => _awaitingAutoGrammarConceptIds.remove(conceptId));
      }
    });
  }

  bool _isAwaitingAutoGrammarForConcept(int conceptId) =>
      _awaitingAutoGrammarConceptIds.contains(conceptId);

  double _normalizedAngle(double angle) {
    final normalized = angle % _fullTurnRadians;
    return normalized < 0 ? normalized + _fullTurnRadians : normalized;
  }

  double _normalizedSignedAngle(double angle) {
    final normalized = _normalizedAngle(angle);
    if (normalized > math.pi) return normalized - _fullTurnRadians;
    return normalized;
  }

  void _flipByOneFace({required bool turnLeft}) {
    // Advance by exactly one half-turn from the latest snapped/queued step.
    // This avoids floating-point dead spots where target == current angle.
    final baseAngle =
        _flipController.isAnimating ? _lastTapTargetAngle : _rotationAngle;
    final snappedBase =
        (baseAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    final target = turnLeft
        ? (snappedBase + _halfTurnRadians)
        : (snappedBase - _halfTurnRadians);
    _lastTapTargetAngle = target;
    _springSnapTo(target);
  }

  double _badgeOpacityFromConfidence(double confidenceScore) {
    final clamped = confidenceScore.clamp(0.0, 1.0);
    return 0.12 + (clamped * 0.06);
  }

  String _badgeTitleWithEllipsis(String title) {
    final trimmed = title.trim();
    if (trimmed.length <= 50) return trimmed;
    return '${trimmed.substring(0, 50)}...';
  }

  double? _renderBoxHeight(GlobalKey key) {
    final ctx = key.currentContext;
    final ro = ctx?.findRenderObject();
    if (ro is RenderBox && ro.hasSize) {
      return ro.size.height;
    }
    return null;
  }

  void _scheduleAsymmetricMeasure() {
    if (!widget.useHubScrollableFaces) return;
    if (_asymMeasurePostFramePending) return;
    _asymMeasurePostFramePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asymMeasurePostFramePending = false;
      if (!mounted || !widget.useHubScrollableFaces) {
        return;
      }
      // Must not read the visible flip Stack: its height follows [asymH] and would
      // poison the baseline when the card is expanded.
      final fh = _renderBoxHeight(_asymFrontMeasureKey);
      final bh = _renderBoxHeight(_asymBackMeasureKey);
      final hRest = _renderBoxHeight(_asymBackRestMeasureKey);
      final innerW = widget.showImage
          ? math.max(1.0, _cardWidth)
          : math.max(1.0, _cardWidth - 32.0);
      var changed = false;
      if (fh != null &&
          fh > 0 &&
          (_asymFrontIntrinsicHeight == null ||
              (fh - _asymFrontIntrinsicHeight!).abs() > 0.5)) {
        _asymFrontIntrinsicHeight = fh;
        changed = true;
      }
      if (bh != null &&
          bh > 0 &&
          (_asymBackIntrinsicHeight == null ||
              (bh - _asymBackIntrinsicHeight!).abs() > 0.5)) {
        _asymBackIntrinsicHeight = bh;
        changed = true;
      }
      final needsBackImageAspect =
          widget.flashcardFacePair.useExplanationBackLayout ||
              widget.flashcardFacePair.isTestingStack;
      if (needsBackImageAspect &&
          widget.showImage &&
          fh != null &&
          hRest != null &&
          fh > 0 &&
          hRest > 0) {
        final avail = fh - hRest;
        final rawAspect = avail > 0 ? innerW / avail : double.infinity;
        final nextAspect = rawAspect.clamp(0.2, _kAsymBackImageAspectMax);
        final prev = _asymComputedBackAspectRatio;
        if (prev == null || (nextAspect - prev).abs() > 0.015) {
          _asymComputedBackAspectRatio = nextAspect;
          changed = true;
        }
      }
      if (changed) setState(() {});
    });
  }

  /// Hub cards: height follows the front face; explanation back can expand with chrome.
  double? _hubCardFixedHeight() {
    if (!widget.useHubScrollableFaces) return null;
    final f = _asymFrontIntrinsicHeight;
    if (f == null || f <= 0) return null;
    if (widget.flashcardFacePair.useExplanationBackLayout) {
      final b = _asymBackIntrinsicHeight;
      if (_asymCardExpanded && b != null && b > f) {
        return math.max(b, f) + _kAsymExpandStripHeight;
      }
    }
    return f;
  }

  /// Show more / less at bottom of back face (inside rotated card), when back is taller than front.
  Widget _buildAsymmetricExpandFooter(BuildContext context) {
    if (!widget.useHubScrollableFaces ||
        !widget.flashcardFacePair.useExplanationBackLayout) {
      return const SizedBox.shrink();
    }
    final fh = _asymFrontIntrinsicHeight;
    final bh = _asymBackIntrinsicHeight;
    final tallEnough = fh != null && bh != null && bh > fh + 20;
    // Collapse control must stay visible after expand even if a frame omits bh/fh.
    if (!tallEnough && !_asymCardExpanded) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final subtleIcon = theme.colorScheme.onSurface.withValues(alpha: 0.45);
    if (_asymCardExpanded) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Tooltip(
          message: l10n?.dictionaryCardShowLess ?? 'Show less',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _asymCardExpanded = false),
              borderRadius: BorderRadius.circular(12),
              splashColor: theme.colorScheme.primary.withValues(alpha: 0.06),
              highlightColor: theme.colorScheme.primary.withValues(alpha: 0.03),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 1, 10, 2),
                child: Icon(
                  Icons.expand_less_rounded,
                  size: 20,
                  color: subtleIcon,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Tooltip(
        message: l10n?.dictionaryCardShowMore ?? 'Show more',
        child: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _asymCardExpanded = true),
              borderRadius: BorderRadius.circular(12),
              splashColor: theme.colorScheme.primary.withValues(alpha: 0.06),
              highlightColor: theme.colorScheme.primary.withValues(alpha: 0.03),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 1, 10, 2),
                child: Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: subtleIcon,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGrammarTagsRow(
    BuildContext context, {
    required List<DictionaryCardGrammarTag> grammarTags,
    required String learningLanguageCode,
  }) {
    final sortedTags = grammarTagsSortedForDisplay(grammarTags);
    return DictionaryItemFadingTagsRow(
      sortedTags: sortedTags,
      learningLanguageCode: learningLanguageCode,
      badgeOpacityFromConfidence: _badgeOpacityFromConfidence,
      badgeTitleWithEllipsis: _badgeTitleWithEllipsis,
    );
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
        final shadowSideShift = 10.0 * math.sin(angle);
        final shadowIntensity = 0.12 + (0.10 * math.sin(angle).abs());
        final isBackVisible = _isBackFaceVisibleForAngle(_rotationAngle);

        final includeHiddenSizingFaces = widget.prelayoutHiddenSizingFaces;
        final hubHForClamp = _hubCardFixedHeight();
        final parentMaxH =
            constraints.maxHeight.isFinite ? constraints.maxHeight : double.infinity;
        final double? displayHubH =
            widget.useHubScrollableFaces && hubHForClamp != null && hubHForClamp > 0
                ? (parentMaxH.isFinite
                    ? math.min(hubHForClamp, parentMaxH)
                    : hubHForClamp)
                : null;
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
              ExcludeSemantics(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0,
                    child: sizingFrontFace,
                  ),
                ),
              ),
              ExcludeSemantics(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0,
                    child: sizingBackFace,
                  ),
                ),
              ),
            ] else if (widget.useHubScrollableFaces &&
                includeHiddenSizingFaces &&
                !skipHubIntrinsicFlipSizing)
              ExcludeSemantics(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0,
                    child: sizingFrontFace,
                  ),
                ),
              ),
            isBackVisible
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    child: visibleBackFace,
                  )
                : visibleFrontFace,
          ],
        );

        Widget decorated = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: shadowIntensity),
                blurRadius: 24,
                spreadRadius: 1.0,
                offset: Offset(shadowSideShift, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: flipStack,
          ),
        );

        if (widget.useHubScrollableFaces &&
            displayHubH != null &&
            displayHubH > 0) {
          // Snap height: [AnimatedSize] + animated keyboard insets stack easing curves.
          decorated = widget.dismissKeyboardOnInteraction
              ? SizedBox(height: displayHubH, child: decorated)
              : AnimatedSize(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeInOutCubic,
                  alignment: Alignment.topCenter,
                  clipBehavior: Clip.none,
                  child: SizedBox(height: displayHubH, child: decorated),
                );
        }

        final transformChild = Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0017)
            ..rotateY(angle)
            ..rotateZ(sideTilt)
            ..scale(_isDraggingHorizontally ? 0.992 : 1.0),
          child: decorated,
        );

        if (!widget.useHubScrollableFaces) {
          return transformChild;
        }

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
                  child: sizingFrontFace,
                ),
              ),
            ),
            ClipRect(
              clipBehavior: Clip.hardEdge,
              child: CustomSingleChildLayout(
                delegate: _DictionaryZeroHeightMeasureDelegate(),
                child: KeyedSubtree(
                  key: _asymBackMeasureKey,
                  child: sizingBackFace,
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
                    child: sizingBackRestFace,
                  ),
                ),
              ),
            transformChild,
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
      onLongPress: _longPressEnabled ? _onLongPress : null,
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

    return Padding(
      padding: widget.cardOuterPaddingOverride ??
          (widget.dismissKeyboardOnInteraction
              ? const EdgeInsets.only(top: 4.0, bottom: 8.0)
              : const EdgeInsets.symmetric(vertical: 8.0)),
      child: result,
    );
  }
}
