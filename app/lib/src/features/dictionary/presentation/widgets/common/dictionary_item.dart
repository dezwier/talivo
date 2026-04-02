import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_logged_out_dummy.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/slidable_lemma_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_drawer.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:provider/provider.dart';

/// Compact concept info for dictionary overview: topic icons and attribution/date.
class _OverviewConceptInfo extends StatelessWidget {
  final PairedDictionaryItem item;

  const _OverviewConceptInfo({
    required this.item,
  });

  @override
  Widget build(BuildContext context) {
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // First line: attribution (or date if missing)
        if ((item.conceptAttribution != null &&
                item.conceptAttribution!.trim().isNotEmpty) ||
            item.photoCreatedAt != null) ...[
          const SizedBox(height: 4),
          Text(
            (item.conceptAttribution != null &&
                    item.conceptAttribution!.trim().isNotEmpty)
                ? item.conceptAttribution!.trim()
                : DateFormat('dd-MM-yyyy').format(item.photoCreatedAt!),
            style: mutedStyle,
            textAlign: TextAlign.start,
            maxLines: null,
            overflow: TextOverflow.visible,
            softWrap: true,
          ),
        ],
        // Second line: topic icons
        if (item.topics.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.start,
            children: item.topics.map<Widget>((topic) {
              final icon =
                  topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                      ? topic['icon'] as String
                      : '📁';
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  icon,
                  style: TextStyle(
                    fontSize: AppTypography.scaleFontSize(16),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

class DictionaryItemWidget extends StatefulWidget {
  final PairedDictionaryItem item;
  final String? sourceLanguageCode;
  final String? targetLanguageCode;
  final Map<String, bool> languageVisibility;
  final List<String> languagesToShow;
  final bool showDescription;
  final bool showExtraInfo;
  final bool showImage;
  final bool showConceptInfo;
  final bool showActionButtons;
  final List<PairedDictionaryItem> allItems;
  final VoidCallback? onTap;
  /// When true, long-press opens edit + learn actions (buttons may be disabled).
  final bool showLongPressActions;
  final bool editEnabled;
  final String editDisabledMessage;
  final VoidCallback onEditPressed;
  final bool learnEnabled;
  final String learnDisabledMessage;
  final VoidCallback onLearnPressed;
  final VoidCallback? onDelete;
  final Function(PairedDictionaryItem)? onItemUpdated;
  final int? currentUserId; // Current logged-in user ID
  final GlobalKey? tutorialCardKey;
  final GlobalKey? tutorialConceptInfoKey;
  final GlobalKey? tutorialLemmasKey;

  const DictionaryItemWidget({
    super.key,
    required this.item,
    this.sourceLanguageCode,
    this.targetLanguageCode,
    required this.languageVisibility,
    required this.languagesToShow,
    this.showDescription = true,
    this.showExtraInfo = true,
    this.showImage = true,
    this.showConceptInfo = true,
    this.showActionButtons = true,
    required this.allItems,
    this.onTap,
    this.showLongPressActions = false,
    this.editEnabled = false,
    this.editDisabledMessage = '',
    required this.onEditPressed,
    this.learnEnabled = false,
    this.learnDisabledMessage = '',
    required this.onLearnPressed,
    this.onDelete,
    this.onItemUpdated,
    this.currentUserId,
    this.tutorialCardKey,
    this.tutorialConceptInfoKey,
    this.tutorialLemmasKey,
  });

  @override
  State<DictionaryItemWidget> createState() => _DictionaryItemWidgetState();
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
  double? _lastMeasuredFaceWidth;
  double? _frontFaceHeight;
  double? _backFaceHeight;
  double? _equalizedFaceHeight;
  bool _measurementQueued = false;
  final GlobalKey _frontFaceMeasureKey = GlobalKey();
  final GlobalKey _backFaceMeasureKey = GlobalKey();
  final Map<String, List<GrammarBreakdownItem>?> _grammarExpandedByFaceKey = {};
  bool _isDraggingHorizontally = false;
  double _lastTapTargetAngle = 0;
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

  /// Small neutral bubble above [anchorContext]'s render box (used for disabled hints).
  void _showNeutralTooltipAbove(BuildContext anchorContext, String message) {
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
      maxLines: 6,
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
    Future.delayed(const Duration(seconds: 2), () {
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
    if (oldWidget.item.conceptId != widget.item.conceptId && _showActionOverlay) {
      _showActionOverlay = false;
    }
    if (oldWidget.item.conceptId != widget.item.conceptId) {
      _flipController.value = 0;
      _lastTapTargetAngle = 0;
      _grammarExpandedByFaceKey.clear();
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
      _invalidateFaceHeightMeasurement();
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
    final target = (projected / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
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
    final target = (_rotationAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    _lastTapTargetAngle = target;
    _springSnapTo(target);
  }

  void _invalidateFaceHeightMeasurement() {
    _frontFaceHeight = null;
    _backFaceHeight = null;
    _equalizedFaceHeight = null;
  }

  void _scheduleFaceHeightMeasurement() {
    if (_measurementQueued) return;
    _measurementQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementQueued = false;
      if (!mounted) return;
      final frontContext = _frontFaceMeasureKey.currentContext;
      final backContext = _backFaceMeasureKey.currentContext;
      if (frontContext == null || backContext == null) return;
      final frontBox = frontContext.findRenderObject() as RenderBox?;
      final backBox = backContext.findRenderObject() as RenderBox?;
      if (frontBox == null || backBox == null) return;
      final measuredFront = frontBox.size.height;
      final measuredBack = backBox.size.height;
      if (measuredFront <= 0 || measuredBack <= 0) return;
      final measuredMax = math.max(measuredFront, measuredBack);
      const tolerance = 0.5;
      final changed = _frontFaceHeight == null ||
          _backFaceHeight == null ||
          _equalizedFaceHeight == null ||
          (measuredFront - _frontFaceHeight!).abs() > tolerance ||
          (measuredBack - _backFaceHeight!).abs() > tolerance ||
          (measuredMax - _equalizedFaceHeight!).abs() > tolerance;
      if (!changed) return;
      setState(() {
        _frontFaceHeight = measuredFront;
        _backFaceHeight = measuredBack;
        _equalizedFaceHeight = measuredMax;
      });
    });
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
      _invalidateFaceHeightMeasurement();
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
    final baseAngle = _flipController.isAnimating ? _lastTapTargetAngle : _rotationAngle;
    final snappedBase =
        (baseAngle / _halfTurnRadians).roundToDouble() * _halfTurnRadians;
    final target =
        turnLeft ? (snappedBase + _halfTurnRadians) : (snappedBase - _halfTurnRadians);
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

  Widget _buildGrammarTagsRow(
    BuildContext context, {
    required List<DictionaryCardGrammarTag> grammarTags,
    required String learningLanguageCode,
  }) {
    final sortedTags = [...grammarTags]
      ..sort((a, b) => b.confidenceScore.compareTo(a.confidenceScore));
    return _FadingHorizontalTagsRow(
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
    final frontFace = _buildCardFace(
      context,
      languageCode: frontLanguageCode,
      isFrontFace: true,
      includeTutorialWrappers: true,
    );
    final backFace = _buildCardFace(
      context,
      languageCode: backLanguageCode,
      isFrontFace: false,
      includeTutorialWrappers: true,
    );
    final cardContent = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite && constraints.maxWidth > 0) {
          _cardWidth = constraints.maxWidth;
        }
        final measurementWidth = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : _cardWidth;
        if (measurementWidth > 0 &&
            (_lastMeasuredFaceWidth == null ||
                (_lastMeasuredFaceWidth! - measurementWidth).abs() > 0.5)) {
          _lastMeasuredFaceWidth = measurementWidth;
          _invalidateFaceHeightMeasurement();
        }
        if (measurementWidth > 0) {
          _scheduleFaceHeightMeasurement();
        }
        // Keep logic unbounded for taps/swipes, but render with a wrapped angle
        // to avoid transform precision drift after many turns.
        final angle = _normalizedSignedAngle(_rotationAngle);
        final normalizedAngle = _normalizedAngle(angle);
        final sideTilt = 0.01 * math.sin(angle);
        final shadowSideShift = 10.0 * math.sin(angle);
        final shadowIntensity = 0.05 + (0.07 * math.sin(angle).abs());
        final isBackVisible =
            normalizedAngle > (math.pi / 2) && normalizedAngle < (3 * math.pi / 2);
        return Stack(
          children: [
            if (measurementWidth > 0)
              Offstage(
                child: IgnorePointer(
                  child: SizedBox(
                    width: measurementWidth,
                    child: Column(
                      children: [
                        SizedBox(
                          key: _frontFaceMeasureKey,
                          child: _buildCardFace(
                            context,
                            languageCode: frontLanguageCode,
                            isFrontFace: true,
                            includeTutorialWrappers: false,
                          ),
                        ),
                        SizedBox(
                          key: _backFaceMeasureKey,
                          child: _buildCardFace(
                            context,
                            languageCode: backLanguageCode,
                            isFrontFace: false,
                            includeTutorialWrappers: false,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0017)
                ..rotateY(angle)
                ..rotateZ(sideTilt)
                ..scale(_isDraggingHorizontally ? 0.992 : 1.0),
              child: DecoratedBox(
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
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.topCenter,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeInOutCubic,
                      constraints: BoxConstraints(
                        minHeight: _equalizedFaceHeight ?? 0,
                      ),
                      child: isBackVisible
                          ? Transform(
                              alignment: Alignment.center,
                              transform: Matrix4.identity()..rotateY(math.pi),
                              child: backFace,
                            )
                          : frontFace,
                    ),
                  ),
                ),
              ),
            ),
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

  Widget _buildDummyCardImage(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
          width: 1,
        ),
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

  Widget _buildCollectorImage(
    BuildContext context,
  ) {
    final fadeColor = Theme.of(context).colorScheme.surface;
    final fadeStops = _imageBottomFadeStopFactors
        .map((factor) => factor * _imageBottomFadePortion)
        .toList(growable: false);

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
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
          if (widget.showConceptInfo)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(1.0, -1.0),
                      radius: 0.72,
                      colors: [
                        Theme.of(context)
                            .colorScheme
                            .scrim
                            .withValues(alpha: 0.66),
                        Theme.of(context)
                            .colorScheme
                            .scrim
                            .withValues(alpha: 0.34),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.24, 1.0],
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
                        required VoidCallback onEnabled,
                        required void Function(BuildContext buttonContext)
                            onDisabled,
                      }) {
                        final iconColor = enabled
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurface
                                .withValues(alpha: 0.38);
                        final tip =
                            enabled ? enabledTooltip : disabledHint;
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
                                    onTap: () {
                                      if (enabled) {
                                        onEnabled();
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
                            onEnabled: _onEditActionTap,
                            onDisabled: (ctx) {
                              if (widget.editDisabledMessage.isNotEmpty) {
                                _showNeutralTooltipAbove(
                                  ctx,
                                  widget.editDisabledMessage,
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
    if (metaText == null) return const SizedBox.shrink();

    final baseColor = Theme.of(context).colorScheme.onSurface;
    return _wrapConceptInfo(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            metaText,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: baseColor.withValues(alpha: 0.62),
                ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 180,
            child: Row(
              children: [
                Expanded(
                  child: Divider(
                    height: 1,
                    thickness: 0.8,
                    color: baseColor.withValues(alpha: 0.12),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.circle,
                    size: 4,
                    color: baseColor.withValues(alpha: 0.2),
                  ),
                ),
                Expanded(
                  child: Divider(
                    height: 1,
                    thickness: 0.8,
                    color: baseColor.withValues(alpha: 0.12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      includeTutorialWrappers: includeTutorialWrappers,
    );
  }

  String? _resolveFaceLanguageCode({required bool isFront}) {
    final fromVisibility = widget.languagesToShow
        .where((code) => code.trim().isNotEmpty)
        .map((code) => code.trim().toLowerCase())
        .toList(growable: false);
    final fromCards = widget.item.cards
        .map((card) => card.languageCode.trim().toLowerCase())
        .where((code) => code.isNotEmpty)
        .toList(growable: false);
    final allCodes = [...fromVisibility, ...fromCards].toSet().toList(growable: false);
    if (allCodes.isEmpty) return null;

    final source = widget.sourceLanguageCode?.trim().toLowerCase();
    final target = widget.targetLanguageCode?.trim().toLowerCase();

    if (isFront) {
      if (target != null && allCodes.contains(target)) return target;
      if (source != null) {
        for (final code in allCodes) {
          if (code != source) return code;
        }
      }
      return allCodes.first;
    }

    if (source != null && allCodes.contains(source)) return source;
    if (target != null) {
      for (final code in allCodes) {
        if (code != target) return code;
      }
    }
    return allCodes.first;
  }

  Widget _buildCardFace(
    BuildContext context, {
    required String? languageCode,
    required bool isFrontFace,
    required bool includeTutorialWrappers,
  }) {
    final faceIdentity = isFrontFace ? 'front' : 'back';
    final faceContent = _buildSingleLanguageFaceContent(
      context,
      languageCode: languageCode,
      includeTutorialWrappers: includeTutorialWrappers,
      faceIdentity: faceIdentity,
    );
    return Container(
      key: ValueKey<String>(
        'dictionary_face_${isFrontFace ? 'front' : 'back'}_'
        '${languageCode ?? 'none'}_'
        '${includeTutorialWrappers ? 'visible' : 'measure'}',
      ),
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: faceContent,
      ),
    );
  }

  Widget _buildSingleLanguageFaceContent(
    BuildContext context, {
    required String? languageCode,
    required bool includeTutorialWrappers,
    required String faceIdentity,
  }) {
    final languageSection = _buildSingleLanguageSection(
      context,
      languageCode: languageCode,
      faceIdentity: faceIdentity,
      includeTutorialWrappers: includeTutorialWrappers,
    );
    if (widget.showImage) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1.0,
            child: _buildCollectorImage(context),
          ),
          if (widget.showConceptInfo) ...[
            const SizedBox(height: 6),
            Center(
              child: _buildCenteredConceptMetadata(
                context,
                includeTutorialWrappers: includeTutorialWrappers,
              ),
            ),
          ],
          const SizedBox(height: 10),
          ..._wrapLemmas(
            [languageSection],
            includeTutorialWrappers: includeTutorialWrappers,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showConceptInfo)
          _wrapConceptInfo(
            _OverviewConceptInfo(item: widget.item),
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
      );
    }
    return _buildPlaceholderSection(
      context,
      languageCode: normalized,
    );
  }

  Widget _buildMissingLanguageSection(BuildContext context) {
    return Text(
      'Language unavailable for this side',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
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
    bool forceMutedTitle = false,
  }) {
    final grammarStateKey = _faceGrammarStateKey(
      faceIdentity: faceIdentity,
      languageCode: languageCode,
      cardId: card.id,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlidableLemmaWidget(
          key: ValueKey<String>(
            'dictionary_lemma_${faceIdentity}_${languageCode.toLowerCase()}_${card.id}',
          ),
          card: card,
          languageCode: languageCode,
          showDescription: widget.showDescription,
          showExtraInfo: widget.showExtraInfo,
          centeredLayout: true,
          mutedTitle: forceMutedTitle,
          showGrammarTags: false,
          showAudio: true,
          enableSlidable: false,
          initialExpandedGrammarItems:
              _grammarExpandedByFaceKey[grammarStateKey],
          onGrammarExpandedItemsChanged: includeTutorialWrappers
              ? (items) => _storeGrammarExpandedItems(grammarStateKey, items)
              : null,
        ),
        if (card.grammarTags.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildGrammarTagsRow(
            context,
            grammarTags: card.grammarTags,
            learningLanguageCode: languageCode,
          ),
        ],
        // Notes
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
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: LanguageFlagWidget(
            languageCode: languageCode,
            size: 18,
          ),
        ),
        const SizedBox(width: 8),
        // Placeholder text
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5.0),
                child: Text(
                  'Lemma to be retrieved',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w400,
                        fontStyle: FontStyle.italic,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
                      ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FadingHorizontalTagsRow extends StatefulWidget {
  final List<DictionaryCardGrammarTag> sortedTags;
  final String learningLanguageCode;
  final double Function(double confidenceScore) badgeOpacityFromConfidence;
  final String Function(String title) badgeTitleWithEllipsis;

  const _FadingHorizontalTagsRow({
    required this.sortedTags,
    required this.learningLanguageCode,
    required this.badgeOpacityFromConfidence,
    required this.badgeTitleWithEllipsis,
  });

  @override
  State<_FadingHorizontalTagsRow> createState() => _FadingHorizontalTagsRowState();
}

class _FadingHorizontalTagsRowState extends State<_FadingHorizontalTagsRow> {
  static const double _fadeWidth = 10;
  final ScrollController _scrollController = ScrollController();
  bool _showLeftFade = false;
  bool _showRightFade = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateFades);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFades());
  }

  void _updateFades() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;

    final showLeftFade = position.pixels > 0.5;
    final showRightFade = position.pixels < (position.maxScrollExtent - 0.5);
    if (showLeftFade == _showLeftFade && showRightFade == _showRightFade) return;

    setState(() {
      _showLeftFade = showLeftFade;
      _showRightFade = showRightFade;
    });
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_updateFades)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fadeColor = Theme.of(context).colorScheme.surface;
    return SizedBox(
      height: 18,
      child: ClipRect(
        child: Stack(
          children: [
            ListView.separated(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              itemCount: widget.sortedTags.length,
              separatorBuilder: (context, separatorIndex) =>
                  const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final tag = widget.sortedTags[index];
                final nativeCode =
                    context.read<AuthProvider>().currentUser?.langNative;
                final canOpen = nativeCode != null && nativeCode.trim().isNotEmpty;
                final bg = Theme.of(context).colorScheme.onSurface.withValues(
                      alpha: widget.badgeOpacityFromConfidence(tag.confidenceScore),
                    );
                return InkWell(
                  onTap: canOpen
                      ? () => showGrammarArticleDrawer(
                            context: context,
                            grammarCatalogId: tag.grammarCatalogId,
                            nativeLanguageCode: nativeCode.trim().toLowerCase(),
                            learningLanguageCode: widget.learningLanguageCode,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.badgeTitleWithEllipsis(tag.title),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            height: 1.05,
                          ),
                    ),
                  ),
                );
              },
            ),
            if (_showLeftFade)
              Positioned(
                top: 0,
                bottom: 0,
                left: 0,
                width: _fadeWidth,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [fadeColor, fadeColor.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showRightFade)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: _fadeWidth,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                        colors: [fadeColor, fadeColor.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

