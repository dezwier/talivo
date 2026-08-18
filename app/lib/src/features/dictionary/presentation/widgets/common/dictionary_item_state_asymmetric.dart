part of 'dictionary_item.dart';

/// Lays out child with full width but reports zero height to parent (for off-screen measurement).
class _DictionaryZeroHeightMeasureDelegate extends SingleChildLayoutDelegate {
  @override
  Size getSize(BoxConstraints constraints) => Size(constraints.maxWidth, 0);

  /// Intrinsic height only. Passing the parent's max height would let [Align] /
  /// [SingleChildScrollView] expand to the lesson [Expanded] region and latch a
  /// stretched shell that no longer flips.
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth);

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset.zero;

  @override
  bool shouldRelayout(covariant SingleChildLayoutDelegate oldDelegate) => false;
}

extension _DictionaryItemStateAsymmetric on _DictionaryItemWidgetState {
  /// Front baseline for expand chrome: lesson cards compare against the latched
  /// input viewport height, not the taller post-evaluation front measure.
  double? _expandFrontBaselineForAsymChrome(double? measuredFront) {
    if (widget.freezeHubDisplayHeight &&
        widget.dismissKeyboardOnInteraction &&
        _latchedHubDisplayHeight != null &&
        _latchedHubDisplayHeight! > 0) {
      return _latchedHubDisplayHeight;
    }
    return measuredFront;
  }

  bool _needsAsymmetricExpandChrome({double? frontHeight, double? backHeight}) {
    final fh = _expandFrontBaselineForAsymChrome(
      frontHeight ?? _asymFrontIntrinsicHeight,
    );
    final bh = backHeight ?? _asymBackIntrinsicHeight;
    if (fh == null || bh == null) return _asymExpandChromeLatched;
    final overflow = bh - fh;
    const hideSlack = 8.0;
    final showAt =
        _DictionaryItemWidgetState._kAsymExpandChromeOverflowThreshold;
    if (_asymExpandChromeLatched) {
      if (overflow < -hideSlack) {
        _asymExpandChromeLatched = false;
        return false;
      }
      return true;
    }
    if (overflow > showAt) {
      _asymExpandChromeLatched = true;
      return true;
    }
    return false;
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
      final hFrontRest = _renderBoxHeight(_asymFrontRestMeasureKey);
      final bh = _renderBoxHeight(_asymBackMeasureKey);
      final hRest = _renderBoxHeight(_asymBackRestMeasureKey);
      final innerW = math.max(1.0, dictionaryCardContentWidth(_cardWidth));
      var changed = false;
      if (fh != null &&
          fh > 0 &&
          (_asymFrontIntrinsicHeight == null ||
              (fh - _asymFrontIntrinsicHeight!).abs() > 0.5)) {
        _asymFrontIntrinsicHeight = fh;
        changed = true;
      }
      if (hFrontRest != null &&
          hFrontRest > 0 &&
          (_asymFrontRestIntrinsicHeight == null ||
              (hFrontRest - _asymFrontRestIntrinsicHeight!).abs() > 0.5)) {
        _asymFrontRestIntrinsicHeight = hFrontRest;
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
              widget.flashcardFacePair.isTestingStack ||
              (widget.dismissKeyboardOnInteraction &&
                  widget.flashcardFacePair.backMode ==
                      DictionaryFacePresentationMode.reproduction);
      if (needsBackImageAspect &&
          widget.showImage &&
          fh != null &&
          hRest != null &&
          fh > 0 &&
          hRest > 0) {
        final targetFrontH = _expandFrontBaselineForAsymChrome(fh) ?? fh;
        final reserveStrip = widget.flashcardFacePair.useExplanationBackLayout &&
            shouldReserveAsymExpandStrip(
              targetFrontHeight: targetFrontH,
              backRestHeight: hRest,
              innerWidth: innerW,
              maxAspect: _DictionaryItemWidgetState._kAsymBackImageAspectMax,
              overflowThreshold: _DictionaryItemWidgetState
                  ._kAsymExpandChromeOverflowThreshold,
            );
        final prev = _asymComputedBackAspectRatio;
        final nextAspect = nextAsymBackImageAspect(
          frontHeight: fh,
          backRestHeight: hRest,
          innerWidth: innerW,
          fullBackHeight: bh,
          previousAspect: prev,
          reserveExpandStrip: reserveStrip,
          expandStripHeight: _DictionaryItemWidgetState._kAsymExpandStripHeight,
          maxAspect: _DictionaryItemWidgetState._kAsymBackImageAspectMax,
        );
        if (prev == null || (nextAspect - prev).abs() > 0.015) {
          _asymComputedBackAspectRatio = nextAspect;
          changed = true;
        }
      }
      if (changed) {
        _asymMeasureRetries = 0;
        _mutateDictionaryItemState(() {});
        return;
      }
      final missingFront = fh == null || fh <= 0;
      if (missingFront &&
          _asymMeasureRetries <
              _DictionaryItemWidgetState._kAsymMeasureMaxRetries) {
        _asymMeasureRetries++;
        _scheduleAsymmetricMeasure();
      }
    });
  }

  /// Target shell height when the explanation back is fully expanded (show-more).
  double? _expandedExplanationBackShellHeight() {
    if (!widget.flashcardFacePair.useExplanationBackLayout) return null;
    final b = _asymBackIntrinsicHeight;
    if (b == null || b <= 0) return null;
    return b + _DictionaryItemWidgetState._kAsymExpandStripHeight;
  }

  /// Hub cards: snap to measured front height; back image aspect is fitted to match.
  double? _hubCardFixedHeight() {
    if (!widget.useHubScrollableFaces) return null;
    final f = _asymFrontIntrinsicHeight;
    if (f == null || f <= 0) return null;
    final collapsedFront = _expandFrontBaselineForAsymChrome(f) ?? f;
    if (widget.flashcardFacePair.useExplanationBackLayout &&
        _asymCardExpanded &&
        _isBackFaceVisibleForAngle(_rotationAngle)) {
      final expanded = _expandedExplanationBackShellHeight();
      if (expanded != null) return expanded;
    }
    return collapsedFront;
  }

  /// Show more / less at bottom of back face (inside rotated card), when back is taller than front.
  Widget _buildAsymmetricExpandFooter(BuildContext context) {
    if (!widget.useHubScrollableFaces ||
        !widget.flashcardFacePair.useExplanationBackLayout) {
      return const SizedBox.shrink();
    }
    final fh = _asymFrontIntrinsicHeight;
    final bh = _asymBackIntrinsicHeight;
    final tallEnough = _needsAsymmetricExpandChrome(frontHeight: fh, backHeight: bh);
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
              onTap: () => _mutateDictionaryItemState(() => _asymCardExpanded = false),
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
              onTap: () => _mutateDictionaryItemState(() => _asymCardExpanded = true),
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
}
