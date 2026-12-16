import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:lfd_ui/lfd_ui.dart' show CardSlab;

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// A theory card in the vocab card's shell (the lesson's word card): as wide, as round, the same
/// shadow, and it turns the same way (tap a half, or drag sideways; the spring of
/// `DictionaryItemWidget`).
///
/// The front is the rule: the image band (when the card has one), the title, the rule and the
/// table. The back is the examples, or with [quiz] the card's question, and the card then starts
/// on its back. Both sides stay built while turned away, so a half-answered question keeps its
/// state. The card is as tall as its taller side (at least as tall as it is wide, at most the
/// room it gets); a side longer than that scrolls inside the card.
class TheoryFlipCard extends StatefulWidget {
  const TheoryFlipCard({
    super.key,
    required this.card,
    this.quiz = false,
    this.answered = false,
    this.onAnswered,
    this.onBackVisibleChanged,
    this.outerPadding = EdgeInsets.zero,
  });

  final TheoryCard card;

  /// The back is the card's question (when it has one) and the card starts on it.
  final bool quiz;

  /// The question shows as done (its answer and explanation).
  final bool answered;
  final ValueChanged<TheoryResult>? onAnswered;

  /// After a frame, whenever the back comes into or leaves view.
  final ValueChanged<bool>? onBackVisibleChanged;
  final EdgeInsets outerPadding;

  static const cardKey = 'theory-flip-card';
  static const frontKey = 'theory-flip-front';
  static const backKey = 'theory-flip-back';
  static const questionKey = 'theory-flip-question';

  @override
  State<TheoryFlipCard> createState() => _TheoryFlipCardState();
}

class _TheoryFlipCardState extends State<TheoryFlipCard> with SingleTickerProviderStateMixin {
  // The turn of DictionaryItemWidget (dictionary_item_state_flip.dart).
  static const double _halfTurn = math.pi;
  static const double _fullTurn = 2 * math.pi;
  static const double _swipeSensitivity = 2;
  static const SpringDescription _spring = SpringDescription(mass: 1.5, stiffness: 100, damping: 12);

  late final AnimationController _turn;
  double _width = 1;
  double _lastTarget = 0;
  late bool _backVisible;
  double? _frontHeight;
  double? _backHeight;

  TheoryQuestion? get _question => widget.quiz ? widget.card.question : null;
  double get _restAngle => widget.quiz ? _halfTurn : 0;

  @override
  void initState() {
    super.initState();
    _backVisible = widget.quiz;
    _lastTarget = _restAngle;
    _turn = AnimationController.unbounded(vsync: this, value: _restAngle)..addListener(_onTurn);
  }

  @override
  void didUpdateWidget(covariant TheoryFlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card.id != widget.card.id || oldWidget.quiz != widget.quiz) {
      _turn.value = _restAngle;
      _lastTarget = _restAngle;
      _backVisible = widget.quiz;
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  void _onTurn() {
    if (!mounted) return;
    final visible = CardSlab.backVisible(_turn.value);
    if (visible != _backVisible) {
      _backVisible = visible;
      // A side turned away keeps no keyboard.
      FocusManager.instance.primaryFocus?.unfocus();
      final report = widget.onBackVisibleChanged;
      if (report != null) {
        SchedulerBinding.instance.addPostFrameCallback((_) {
          if (mounted) report(visible);
        });
      }
    }
    setState(() {});
  }

  double _snapped(double angle) => (angle / _halfTurn).roundToDouble() * _halfTurn;

  void _springTo(double target, {double velocity = 0}) {
    _turn.animateWith(SpringSimulation(_spring, _turn.value, target, velocity));
  }

  void _turnOneSide({required bool left}) {
    final base = _snapped(_turn.isAnimating ? _lastTarget : _turn.value);
    _lastTarget = left ? base + _halfTurn : base - _halfTurn;
    _springTo(_lastTarget);
  }

  void _onDragStart(DragStartDetails details) {
    _turn.stop();
    _lastTarget = _snapped(_turn.value);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final dx = details.primaryDelta ?? 0;
    if (dx == 0) return;
    _turn.value = _turn.value - (dx / math.max(_width, 1)) * _swipeSensitivity * _halfTurn;
  }

  void _onDragEnd(DragEndDetails details) {
    final width = math.max(_width, 1);
    final vx = details.velocity.pixelsPerSecond.dx;
    final fling = vx.abs() > 700 ? -(vx / width) * 0.18 : 0.0;
    _lastTarget = _snapped(_turn.value + fling);
    _springTo(_lastTarget, velocity: -(vx / width) * _swipeSensitivity * _halfTurn * 0.52);
  }

  void _onDragCancel() {
    _lastTarget = _snapped(_turn.value);
    _springTo(_lastTarget);
  }

  static double _signed(double angle) {
    final n = angle % _fullTurn;
    final positive = n < 0 ? n + _fullTurn : n;
    return positive > math.pi ? positive - _fullTurn : positive;
  }

  void _measured({double? front, double? back}) {
    if (!mounted) return;
    if ((front == null || front == _frontHeight) && (back == null || back == _backHeight)) return;
    setState(() {
      _frontHeight = front ?? _frontHeight;
      _backHeight = back ?? _backHeight;
    });
  }

  Widget _side(Widget content, {required ValueChanged<double> onHeight}) {
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      child: _MeasuredSide(onHeight: onHeight, child: content),
    );
  }

  Widget _front() {
    final card = widget.card;
    final table = card.content.table;
    final imageUrl = card.imageUrl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (imageUrl != null) TheoryCardImageBand(url: imageUrl),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TheoryCardRule(content: card.content),
              if (table != null) ...[
                const SizedBox(height: 12),
                TheoryCardTable(table: table),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _back() {
    final question = _question;
    final content = widget.card.content;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: question != null
          ? TheoryQuestionView(
              key: const ValueKey<String>(TheoryFlipCard.questionKey),
              question: question,
              answered: widget.answered,
              onAnswered: (result) => widget.onAnswered?.call(result),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (content.examples.isEmpty)
                  TheoryCardRule(content: content)
                else ...[
                  if (content.title.isNotEmpty) ...[
                    Text(
                      content.title,
                      style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TheoryCardExamples(examples: content.examples),
                ],
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cardContent = LayoutBuilder(
      builder: (context, constraints) {
        final layoutWidth = constraints.maxWidth;
        if (layoutWidth.isFinite && layoutWidth > 0) _width = layoutWidth;
        final contentWidth = dictionaryCardContentWidth(layoutWidth);
        final maxHeight = constraints.maxHeight;
        final minHeight = math.min(contentWidth, maxHeight);
        var height = math.max(math.max(_frontHeight ?? 0, _backHeight ?? 0), minHeight);
        if (maxHeight.isFinite) height = math.min(height, maxHeight);
        final angle = _signed(_turn.value);
        final backVisible = CardSlab.backVisible(_turn.value);
        final card = SizedBox(
          key: const ValueKey<String>(TheoryFlipCard.cardKey),
          width: contentWidth,
          height: height,
          child: CardSlab(
            angle: angle,
            tilt: 0.01 * math.sin(angle),
            borderRadius: 16,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              boxShadow: dictionaryCardBoxShadow(flipAngleRadians: angle),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Offstage(
                  key: const ValueKey<String>(TheoryFlipCard.frontKey),
                  offstage: backVisible,
                  child: _side(_front(), onHeight: (h) => _measured(front: h)),
                ),
                Offstage(
                  key: const ValueKey<String>(TheoryFlipCard.backKey),
                  offstage: !backVisible,
                  // Un-mirrors the back; hit tests must skip it as they skip the slab's turn.
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    transformHitTests: false,
                    child: _side(_back(), onHeight: (h) => _measured(back: h)),
                  ),
                ),
              ],
            ),
          ),
        );
        // Hidden until both sides are measured, so the card never shows at a passing height.
        return Opacity(
          opacity: _frontHeight != null && _backHeight != null ? 1 : 0,
          child: dictionaryCardInteractionShell(
            layoutWidth: layoutWidth,
            horizontalInset: dictionaryCardHorizontalInset(flipAngleRadians: angle),
            turning: math.sin(angle).abs() > 0.15,
            card: card,
          ),
        );
      },
    );
    return Padding(
      padding: widget.outerPadding,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) => _turnOneSide(left: details.localPosition.dx <= _width / 2),
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        onHorizontalDragCancel: _onDragCancel,
        child: cardContent,
      ),
    );
  }
}

/// Reports its child's height after each layout that changes it.
class _MeasuredSide extends SingleChildRenderObjectWidget {
  const _MeasuredSide({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasuredSide(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasuredSide renderObject) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderMeasuredSide extends RenderProxyBox {
  _RenderMeasuredSide(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _reported) return;
    _reported = height;
    SchedulerBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}
