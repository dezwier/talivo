import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:lfd_ui/lfd_ui.dart' show CardSlab;

import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_exercise_frame.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/marked_example.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_card_art.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_font.dart';

/// The two sides of a symbol's card, as a word's card has them: its front and its back.
enum SymbolCardSide {
  /// The script alone: the symbol, large, and the button that says it.
  immersion,

  /// What it is: its sound in Latin letters, and the word read and translated.
  explanation,
}

/// A symbol as a card in the word card's shell (as wide, as round, the same shadow and turn: tap
/// a half or drag sideways). Its front is the immersion side, its back the explanation side. Each
/// side has a band of art at its top ([SymbolCardArt], in its deck's colours), as a rule's card.
class SymbolFlipCard extends StatefulWidget {
  const SymbolFlipCard({
    super.key,
    required this.card,
    this.learningLanguage,
    this.look,
    this.firstSide = SymbolCardSide.immersion,
    this.sayOnOpen = true,
    this.test = false,
  });

  /// The front asks instead of showing ([CardsView]'s test): the sound alone, to recall the
  /// symbol from; nothing is said. The back explains as ever.
  final bool test;

  final SymbolCard card;
  final String? learningLanguage;

  /// The symbol's deck (named on each side) and its art; null: a plain card.
  final SymbolCardLook? look;

  /// The side it opens on: in a lesson an answered symbol opens on its explanation.
  final SymbolCardSide firstSide;

  /// Whether the symbol is said as the card opens (a lesson that just said it passes false).
  final bool sayOnOpen;

  static const frontArtHeight = 132.0;
  static const backArtHeight = 100.0;

  static const cardKey = 'symbol-flip-card';
  static const exampleKey = 'symbol-flip-example';
  static String sideKey(SymbolCardSide side) => 'symbol-flip-${side.name}';

  @override
  State<SymbolFlipCard> createState() => _SymbolFlipCardState();
}

class _SymbolFlipCardState extends State<SymbolFlipCard> with SingleTickerProviderStateMixin {
  // The turn of the word card (dictionary_item_state_flip.dart), as the theory card's.
  static const double _halfTurn = math.pi;
  static const double _fullTurn = 2 * math.pi;
  static const double _swipeSensitivity = 2;
  static const SpringDescription _spring = SpringDescription(mass: 1.5, stiffness: 100, damping: 12);

  late final AnimationController _turn =
      AnimationController.unbounded(vsync: this, value: widget.firstSide.index * _halfTurn)..addListener(_onTurn);
  double _width = 1;
  late double _lastTarget = widget.firstSide.index * _halfTurn;
  late int _shown = widget.firstSide.index;

  @override
  void initState() {
    super.initState();
    if (widget.sayOnOpen && !widget.test) {
      SymbolAudioService.instance.play(widget.card, learningLanguage: widget.learningLanguage ?? '');
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  /// How many half turns the card has made: the side that shows.
  int get _halfTurns => (_turn.value / _halfTurn).round();

  SymbolCardSide get _side => SymbolCardSide.values[_halfTurns % SymbolCardSide.values.length];

  void _onTurn() {
    if (!mounted) return;
    final now = _halfTurns;
    if (now != _shown) {
      _shown = now;
      // Back at the script, it is said again.
      if (_side == SymbolCardSide.immersion && !widget.test) {
        SymbolAudioService.instance.play(widget.card, learningLanguage: widget.learningLanguage ?? '');
      }
    }
    setState(() {});
  }

  double _snapped(double angle) => (angle / _halfTurn).roundToDouble() * _halfTurn;

  void _springTo(double target, {double velocity = 0}) =>
      _turn.animateWith(SpringSimulation(_spring, _turn.value, target, velocity));

  void _turnOneSide({required bool forward}) {
    final base = _snapped(_turn.isAnimating ? _lastTarget : _turn.value);
    _lastTarget = forward ? base + _halfTurn : base - _halfTurn;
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

  Widget _content(BuildContext context, SymbolCardSide side) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final card = widget.card;
    final example = card.example;
    final muted = theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant);
    final speaker = SymbolSoundButton(card: card, learningLanguage: widget.learningLanguage, size: 52);
    Widget glyph(double size, {Color? color}) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            card.symbol,
            maxLines: 1,
            style: symbolFont(TextStyle(fontSize: size, height: 1.15, color: color ?? scheme.onSurface)),
          ),
        );
    final sound = Text(
      card.sound,
      textAlign: TextAlign.center,
      style: theme.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
    );
    return switch (side) {
      SymbolCardSide.immersion when widget.test => sound,
      SymbolCardSide.immersion => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            glyph(200),
            const SizedBox(height: 16),
            speaker,
          ],
        ),
      SymbolCardSide.explanation => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            glyph(72, color: scheme.onSurfaceVariant),
            const SizedBox(height: 8),
            sound,
            if (example != null) ...[
              const SizedBox(height: 20),
              Divider(color: scheme.outline.withValues(alpha: 0.2), indent: 32, endIndent: 32),
              const SizedBox(height: 16),
              Text.rich(
                markedExample(example.text, example.mark, symbol: card.symbol, marked: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700)),
                key: const ValueKey<String>(SymbolFlipCard.exampleKey),
                textAlign: TextAlign.center,
                style: symbolFont((card.traceOnly ? theme.textTheme.headlineLarge : theme.textTheme.headlineSmall) ?? const TextStyle()),
              ),
              if (example.romanization.isNotEmpty) Text(example.romanization, textAlign: TextAlign.center, style: muted),
              if (example.meaning != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    example.meaning!,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ],
        ),
    };
  }

  Widget _face(BuildContext context, SymbolCardSide side) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final look = widget.look;
    final deckName = look?.deckName ?? '';
    final front = side == SymbolCardSide.immersion;
    return ClipRRect(
      key: ValueKey<String>(SymbolFlipCard.sideKey(side)),
      borderRadius: BorderRadius.circular(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (look != null)
            SizedBox(
              height: front ? SymbolFlipCard.frontArtHeight : SymbolFlipCard.backArtHeight,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  SymbolCardArt.of(
                    look,
                    key: const ValueKey<String>(SymbolCardArt.artKey),
                    fade: front ? 0.4 : 0.5,
                  ),
                  if (deckName.isNotEmpty)
                    Positioned(
                      left: 14,
                      top: 14,
                      // The deck on the card's surface colour, as a rule's topic on its art.
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(999)),
                        child: Text(
                          deckName,
                          style: theme.textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface, letterSpacing: 0.2),
                        ),
                      ),
                    ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: SizedBox(
                height: 20,
                child: Text(
                  deckName,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant, letterSpacing: 0.6),
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Center(child: SingleChildScrollView(child: _content(context, side))),
            ),
          ),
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
        final height = constraints.maxHeight.isFinite ? constraints.maxHeight : contentWidth * 4 / 3;
        final angle = _signed(_turn.value);
        final face = _face(context, _side);
        final card = SizedBox(
          key: const ValueKey<String>(SymbolFlipCard.cardKey),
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
            // The slab's back is mirrored: a side that shows on it is turned back to read.
            child: CardSlab.backVisible(_turn.value)
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(math.pi),
                    transformHitTests: false,
                    child: face,
                  )
                : face,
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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) => _turnOneSide(forward: details.localPosition.dx > _width / 2),
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: _onDragCancel,
      child: cardContent,
    );
  }
}
