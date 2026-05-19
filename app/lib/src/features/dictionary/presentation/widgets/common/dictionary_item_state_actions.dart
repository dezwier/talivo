part of 'dictionary_item.dart';

extension _DictionaryItemStateActions on _DictionaryItemWidgetState {
  void _onLongPress() {
    if (!_longPressEnabled || _showActionOverlay) return;
    HapticFeedback.mediumImpact();
    _mutateDictionaryItemState(() => _showActionOverlay = true);
  }

  void _hideActionOverlay() {
    if (!_showActionOverlay) return;
    _mutateDictionaryItemState(() => _showActionOverlay = false);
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
      if (!anchorContext.mounted) return;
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
                padding: const EdgeInsets.symmetric(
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
}
