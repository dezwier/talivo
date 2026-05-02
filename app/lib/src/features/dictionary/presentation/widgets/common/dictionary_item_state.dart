part of 'dictionary_item.dart';

/// Lays out child with full width but reports zero height to parent (for off-screen measurement).
class _DictionaryZeroHeightMeasureDelegate extends SingleChildLayoutDelegate {
  @override
  Size getSize(BoxConstraints constraints) =>
      Size(constraints.maxWidth, 0);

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
  bool _showActionOverlay = false;
  late final AnimationController _flipController;
  double _cardWidth = 1;
  final Map<String, List<GrammarBreakdownItem>?> _grammarExpandedByFaceKey = {};
  final Set<String> _generatingMissingLemmaKeys = <String>{};
  bool _isDraggingHorizontally = false;
  double _lastTapTargetAngle = 0;
  final GlobalKey _asymBackMeasureKey = GlobalKey();
  final GlobalKey _asymFlipStackKey = GlobalKey();
  double? _asymFrontIntrinsicHeight;
  double? _asymBackIntrinsicHeight;
  bool _asymCardExpanded = false;
  static const double _halfTurnRadians = math.pi;
  static const double _fullTurnRadians = 2 * math.pi;
  // >1.0 means less drag distance needed to rotate the same amount.
  static const double _swipeSensitivity = 2;

  bool get _longPressEnabled =>
      widget.showLongPressActions &&
      widget.showImage &&
      widget.item.conceptId != 0;

  double get _rotationAngle => _flipController.value;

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

  void _onLearnActionTap() {
    if (widget.learnEnabled) {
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
    )..addListener(() {
        if (!mounted) return;
        setState(() {});
      });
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
      _grammarExpandedByFaceKey.clear();
      _asymFrontIntrinsicHeight = null;
      _asymBackIntrinsicHeight = null;
      _asymCardExpanded = false;
    }
    if (oldWidget.item != widget.item ||
        oldWidget.showImage != widget.showImage ||
        oldWidget.showConceptInfo != widget.showConceptInfo ||
        oldWidget.showDescription != widget.showDescription ||
        oldWidget.showExtraInfo != widget.showExtraInfo ||
        oldWidget.showLongPressActions != widget.showLongPressActions ||
        oldWidget.sourceLanguageCode != widget.sourceLanguageCode ||
        oldWidget.targetLanguageCode != widget.targetLanguageCode ||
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
    if (!widget.asymmetricDictionaryFaces) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.asymmetricDictionaryFaces) return;
      final fh = _renderBoxHeight(_asymFlipStackKey);
      final bh = _renderBoxHeight(_asymBackMeasureKey);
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
      if (changed) setState(() {});
    });
  }

  double? _asymmetricOuterHeight() {
    if (!widget.asymmetricDictionaryFaces) return null;
    final f = _asymFrontIntrinsicHeight;
    final b = _asymBackIntrinsicHeight;
    if (f == null || f <= 0) return null;
    if (_asymCardExpanded && b != null && b > f) {
      return b > f ? b : f;
    }
    return f;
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
    final visibleFrontFace = _buildCardFace(
      context,
      languageCode: frontLanguageCode,
      isFrontFace: true,
      includeTutorialWrappers: true,
    );
    final visibleBackFace = _buildCardFace(
      context,
      languageCode: backLanguageCode,
      isFrontFace: false,
      includeTutorialWrappers: true,
    );
    // Hidden sizing faces must not include tutorial wrappers/GlobalKeys.
    final sizingFrontFace = _buildCardFace(
      context,
      languageCode: frontLanguageCode,
      isFrontFace: true,
      includeTutorialWrappers: false,
    );
    final sizingBackFace = _buildCardFace(
      context,
      languageCode: backLanguageCode,
      isFrontFace: false,
      includeTutorialWrappers: false,
    );
    final cardContent = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
          _cardWidth = constraints.maxWidth;
        }
        if (widget.asymmetricDictionaryFaces) {
          _scheduleAsymmetricMeasure();
        }
        // Keep logic unbounded for taps/swipes, but render with a wrapped angle
        // to avoid transform precision drift after many turns.
        final angle = _normalizedSignedAngle(_rotationAngle);
        final normalizedAngle = _normalizedAngle(angle);
        final sideTilt = 0.01 * math.sin(angle);
        final shadowSideShift = 10.0 * math.sin(angle);
        final shadowIntensity = 0.05 + (0.07 * math.sin(angle).abs());
        final isBackVisible = normalizedAngle > (math.pi / 2) &&
            normalizedAngle < (3 * math.pi / 2);

        final flipStack = Stack(
          key: widget.asymmetricDictionaryFaces ? _asymFlipStackKey : null,
          alignment: Alignment.topCenter,
          children: [
            if (!widget.asymmetricDictionaryFaces) ...[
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
            ] else
              ExcludeSemantics(
                child: IgnorePointer(
                  child: Opacity(
                    opacity: 0,
                    child: sizingFrontFace,
                  ),
                ),
              ),
            Positioned.fill(
              child: isBackVisible
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()..rotateY(math.pi),
                      child: visibleBackFace,
                    )
                  : visibleFrontFace,
            ),
          ],
        );

        Widget decorated = DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: shadowIntensity),
                blurRadius: 18,
                offset: Offset(shadowSideShift, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: flipStack,
          ),
        );

        final asymH = _asymmetricOuterHeight();
        if (widget.asymmetricDictionaryFaces && asymH != null && asymH > 0) {
          decorated = SizedBox(
            height: asymH,
            child: ClipRect(
              clipBehavior: Clip.hardEdge,
              child: decorated,
            ),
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

        final theme = Theme.of(context);
        final l10n = AppLocalizations.of(context);
        final fh = _asymFrontIntrinsicHeight;
        final bh = _asymBackIntrinsicHeight;
        final showExpandChrome = widget.asymmetricDictionaryFaces &&
            isBackVisible &&
            !_asymCardExpanded &&
            fh != null &&
            bh != null &&
            bh > fh + 8;
        final showCollapseChrome = widget.asymmetricDictionaryFaces &&
            isBackVisible &&
            _asymCardExpanded &&
            fh != null &&
            bh != null &&
            bh > fh + 8;

        final overlayStack = Stack(
          clipBehavior: Clip.none,
          children: [
            transformChild,
            if (showExpandChrome)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => setState(() => _asymCardExpanded = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            theme.colorScheme.surface.withValues(alpha: 0),
                            theme.colorScheme.surface,
                          ],
                        ),
                      ),
                      child: Center(
                        child: Text(
                          l10n?.dictionaryCardShowMore ?? 'Show more',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (showCollapseChrome)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Center(
                  child: TextButton(
                    onPressed: () => setState(() => _asymCardExpanded = false),
                    child: Text(l10n?.dictionaryCardShowLess ?? 'Show less'),
                  ),
                ),
              ),
          ],
        );

        if (!widget.asymmetricDictionaryFaces) {
          return overlayStack;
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
                  key: _asymBackMeasureKey,
                  child: sizingBackFace,
                ),
              ),
            ),
            overlayStack,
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
      onHorizontalDragStart: _onHorizontalDragStart,
      onHorizontalDragUpdate: _onHorizontalDragUpdate,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      onHorizontalDragCancel: _onHorizontalDragCancel,
      child: cardContent,
    );

    final result = widget.tutorialCardKey != null
        ? RepaintBoundary(key: widget.tutorialCardKey, child: wrappedCard)
        : wrappedCard;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: result,
    );
  }

}
