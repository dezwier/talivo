import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:lfd_ui/lfd_ui.dart' show CardSlab;

import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/reading_help_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_close_body.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/reading_help.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_hero.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_example_audio_button.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// A theory card in the vocab card's shell (the lesson's word card): as wide, as round, the same
/// shadow, and it turns the same way (tap a half, or drag sideways; the spring of
/// `DictionaryItemWidget`).
///
/// The front is the rule: the hero (the card's image, else its drawn art, with the topic and the
/// key on it), the title, the rule and the table. The back is the examples, or with [quiz] the
/// card's question, and the card then starts on its back and does not turn (tap or drag) until
/// the question is answered (right, or revealed: [TheoryQuestionView]) or shown as [answered].
/// Both sides stay built while turned away. Like the word card in a lesson, its height is the room the lesson gives it, not its
/// content: one height for every side and every card, image or not, before and after answering.
/// The rule and the examples always fit and never scroll: the art band gives up height first, and
/// content longer still is drawn smaller ([_FitSide]). Only a question longer than the card scrolls.
///
/// A card in a script the learner may not read yet comes with readings: its texts show how they
/// are read in Latin letters while the reading help is on ([ReadingHelpController], [ReadingHelp]).
class TheoryFlipCard extends StatefulWidget {
  const TheoryFlipCard({
    super.key,
    required this.card,
    this.quiz = false,
    this.answered = false,
    this.onAnswered,
    this.onBackVisibleChanged,
    this.outerPadding = EdgeInsets.zero,
    this.learningLanguage,
    this.streak,
    this.closeActions,
  });

  /// A fill-in question's buttons outside the card ([TheoryQuestionView.closeActions]).
  final QuestionCloseActions? closeActions;

  final TheoryCard card;

  /// A lesson's run of first-try right answers, shown above the question ([TheoryQuestionView.streak]).
  final int? streak;

  /// The card's learning language: when it has TTS, each example on the back has a speaker.
  final String? learningLanguage;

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
  static const fitBodyKey = 'theory-flip-fit-body';

  /// Height ÷ width where the card gets no bounded height (e.g. in a scroll view).
  static const unboundedAspect = 4 / 3;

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

  TheoryQuestion? get _question => widget.quiz ? widget.card.question : null;
  double get _restAngle => widget.quiz ? _halfTurn : 0;

  /// The question answered on this card.
  bool _answeredHere = false;

  /// A quiz waits for its answer before it turns.
  bool get _locked => _question != null && !widget.answered && !_answeredHere;

  @override
  void initState() {
    super.initState();
    _backVisible = widget.quiz;
    _lastTarget = _restAngle;
    _turn = AnimationController.unbounded(vsync: this, value: _restAngle)..addListener(_onTurn);
    _bindReadings();
    unawaited(ReadingHelpController.instance.load());
  }

  /// The readings of the card's faces and of its question, in one map.
  Map<String, String> _readings = const {};

  void _bindReadings() {
    final card = widget.card;
    _readings = {...card.content.readings, ...?card.question?.readings};
  }

  @override
  void didUpdateWidget(covariant TheoryFlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.card, widget.card)) _bindReadings();
    if (oldWidget.card.id != widget.card.id || oldWidget.quiz != widget.quiz) {
      _turn.value = _restAngle;
      _lastTarget = _restAngle;
      _backVisible = widget.quiz;
      _answeredHere = false;
    }
  }

  void _onAnswered(TheoryResult result) {
    setState(() => _answeredHere = true);
    widget.onAnswered?.call(result);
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
    if (_locked) return;
    final base = _snapped(_turn.isAnimating ? _lastTarget : _turn.value);
    _lastTarget = left ? base + _halfTurn : base - _halfTurn;
    _springTo(_lastTarget);
  }

  // A locked quiz still takes the drag, so it moves nothing else (the lesson's pages).
  void _onDragStart(DragStartDetails details) {
    if (_locked) return;
    _turn.stop();
    _lastTarget = _snapped(_turn.value);
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final dx = details.primaryDelta ?? 0;
    if (dx == 0 || _locked) return;
    _turn.value = _turn.value - (dx / math.max(_width, 1)) * _swipeSensitivity * _halfTurn;
  }

  void _onDragEnd(DragEndDetails details) {
    if (_locked) return;
    final width = math.max(_width, 1);
    final vx = details.velocity.pixelsPerSecond.dx;
    final fling = vx.abs() > 700 ? -(vx / width) * 0.18 : 0.0;
    _lastTarget = _snapped(_turn.value + fling);
    _springTo(_lastTarget, velocity: -(vx / width) * _swipeSensitivity * _halfTurn * 0.52);
  }

  void _onDragCancel() {
    if (_locked) return;
    _lastTarget = _snapped(_turn.value);
    _springTo(_lastTarget);
  }

  static double _signed(double angle) {
    final n = angle % _fullTurn;
    final positive = n < 0 ? n + _fullTurn : n;
    return positive > math.pi ? positive - _fullTurn : positive;
  }

  Widget _side(Widget content) {
    return SingleChildScrollView(physics: const ClampingScrollPhysics(), child: content);
  }

  /// The hero, the title (unless the hero holds it), the rule and the table; at the foot of the
  /// card a hint that the examples are on the back. All of it fits the card ([_FitSide]).
  Widget _front() {
    final card = widget.card;
    final table = card.content.table;
    final hint = _question == null && card.content.examples.isNotEmpty;
    return _FitSide(
      hero: TheoryCardHero(card: card),
      heroHeight: TheoryCardHero.height,
      heroMinHeight: TheoryCardHero.minHeight,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TheoryCardRule(content: card.content, showTitle: !TheoryCardHero.showsTitle(card)),
            if (table != null) ...[
              const SizedBox(height: 14),
              TheoryCardTable(table: table),
            ],
          ],
        ),
      ),
      foot: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: hint ? const TheoryCardFlipHint() : const SizedBox.shrink(),
      ),
    );
  }

  /// The question; else the examples under a short band like the front's ("Examples" and the key),
  /// each with a speaker when [speakers] (the learning language has TTS); a card without examples
  /// shows its rule.
  Widget _back({required bool speakers}) {
    final question = _question;
    final card = widget.card;
    final content = card.content;
    final theme = Theme.of(context);
    const padding = EdgeInsets.fromLTRB(18, 16, 18, 16);
    if (question != null) {
      // A question is answered in place (it may hold a field): longer than the card, it scrolls.
      return _side(Padding(
        padding: padding,
        child: TheoryQuestionView(
          key: const ValueKey<String>(TheoryFlipCard.questionKey),
          question: question,
          answered: widget.answered,
          onAnswered: _onAnswered,
          streak: widget.streak,
          closeActions: widget.closeActions,
        ),
      ));
    }
    if (content.examples.isEmpty) {
      return _FitSide(body: Padding(padding: padding, child: TheoryCardRule(content: content)));
    }
    final title = !TheoryCardHero.showsTitle(card) && content.title.isNotEmpty;
    return _FitSide(
      hero: TheoryCardHero.back(card: card),
      heroHeight: TheoryCardHero.backHeight,
      heroMinHeight: TheoryCardHero.backMinHeight,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title || _readings.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(
                    child: title
                        ? QuestionText(
                            content.title,
                            textAlign: TextAlign.start,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  const ReadingHelpToggle(),
                ],
              ),
              const SizedBox(height: 14),
            ],
            TheoryCardExamples(examples: content.examples, cardId: card.id, audio: speakers),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final speakers = theoryExampleAudio(context, widget.learningLanguage);
    final cardContent = LayoutBuilder(
      builder: (context, constraints) {
        final layoutWidth = constraints.maxWidth;
        if (layoutWidth.isFinite && layoutWidth > 0) _width = layoutWidth;
        final contentWidth = dictionaryCardContentWidth(layoutWidth);
        final height =
            constraints.maxHeight.isFinite ? constraints.maxHeight : contentWidth * TheoryFlipCard.unboundedAspect;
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
                  child: _front(),
                ),
                Offstage(
                  key: const ValueKey<String>(TheoryFlipCard.backKey),
                  offstage: !backVisible,
                  // Un-mirrors the back; hit tests must skip it as they skip the slab's turn.
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    transformHitTests: false,
                    child: _back(speakers: speakers),
                  ),
                ),
              ],
            ),
          ),
        );
        return dictionaryCardInteractionShell(
          layoutWidth: layoutWidth,
          horizontalInset: dictionaryCardHorizontalInset(flipAngleRadians: angle),
          turning: math.sin(angle).abs() > 0.15,
          card: card,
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
        child: ListenableBuilder(
          listenable: ReadingHelpController.instance,
          builder: (context, child) => ReadingHelp(
            readings: _readings,
            on: ReadingHelpController.instance.showsFor(widget.card.cefr),
            child: child!,
          ),
          child: cardContent,
        ),
      ),
    );
  }
}

/// A side of the card that always fits it, without scrolling: [hero] (the art band) at the top,
/// [body] under it, [foot] at the card's foot. The band is [heroHeight] high while there is room
/// and gives up height, down to [heroMinHeight], when [body] needs it; a [body] longer still is
/// drawn smaller, whole.
class _FitSide extends StatelessWidget {
  const _FitSide({required this.body, this.hero, this.heroHeight = 0, this.heroMinHeight = 0, this.foot});

  final Widget? hero;
  final double heroHeight;
  final double heroMinHeight;
  final Widget body;
  final Widget? foot;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => CustomMultiChildLayout(
        delegate: _FitSideDelegate(
          heroHeight: hero == null ? 0 : heroHeight,
          heroMinHeight: hero == null ? 0 : heroMinHeight,
        ),
        children: [
          if (hero != null) LayoutId(id: _FitPart.hero, child: hero!),
          LayoutId(
            id: _FitPart.body,
            child: FittedBox(
              key: const ValueKey<String>(TheoryFlipCard.fitBodyKey),
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: SizedBox(width: constraints.maxWidth, child: body),
            ),
          ),
          if (foot != null) LayoutId(id: _FitPart.foot, child: foot!),
        ],
      ),
    );
  }
}

enum _FitPart { hero, body, foot }

class _FitSideDelegate extends MultiChildLayoutDelegate {
  _FitSideDelegate({required this.heroHeight, required this.heroMinHeight});

  final double heroHeight;
  final double heroMinHeight;

  @override
  void performLayout(Size size) {
    final footHeight =
        hasChild(_FitPart.foot) ? layoutChild(_FitPart.foot, BoxConstraints.tightFor(width: size.width)).height : 0.0;
    final minHero = math.min(heroMinHeight, size.height);
    final body = layoutChild(
      _FitPart.body,
      BoxConstraints(maxWidth: size.width, maxHeight: math.max(0.0, size.height - footHeight - minHero)),
    );
    final double hero =
        (size.height - footHeight - body.height).clamp(minHero, math.max(minHero, heroHeight)).toDouble();
    if (hasChild(_FitPart.hero)) {
      layoutChild(_FitPart.hero, BoxConstraints.tightFor(width: size.width, height: hero));
      positionChild(_FitPart.hero, Offset.zero);
    }
    final top = hasChild(_FitPart.hero) ? hero : 0.0;
    positionChild(_FitPart.body, Offset((size.width - body.width) / 2, top));
    if (hasChild(_FitPart.foot)) {
      positionChild(_FitPart.foot, Offset(0, size.height - footHeight));
    }
  }

  @override
  bool shouldRelayout(_FitSideDelegate oldDelegate) =>
      oldDelegate.heroHeight != heroHeight || oldDelegate.heroMinHeight != heroMinHeight;
}
