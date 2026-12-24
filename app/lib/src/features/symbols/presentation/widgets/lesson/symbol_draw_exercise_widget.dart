import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_evaluation_bottom_actions.dart';
import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/data/symbol_audio_service.dart';
import 'package:archipelago/src/features/symbols/domain/drawing_verdict.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/trace_check.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/drawing_pad.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/glyph_paint.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_exercise_frame.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

enum _Phase { drawing, checking, selfCheck, done }

/// Writing a symbol with a finger, in two strengths.
///
/// **Trace** ([ExerciseType.symbolTrace]): the symbol shows faintly and is drawn over. Check
/// compares the ink with the symbol as shown ([checkTrace]): right at once is a success; when
/// parts are missed they turn red and the learner goes on, and getting there then is a hint.
///
/// **Draw** ([ExerciseType.symbolDraw]): an empty square, the sound as the question. Check asks
/// the handwriting [reader] what the drawing reads as ([drawingVerdict]): the symbol is a
/// success (a hint when Show was used first), anything else a fail, with what it read as and the
/// right symbol over the drawing. Without a reader (no model yet, an unsupported phone) the right
/// symbol shows and the learner says whether they had it.
///
/// Once it is answered the symbol's card shows, to turn, under what the check said.
///
/// Skip gives up (a fail). After a fail "Mark as correct" overrules the check, as for a typed
/// answer: no reader is always right about handwriting.
class SymbolDrawExerciseWidget extends StatefulWidget {
  const SymbolDrawExerciseWidget({
    super.key,
    required this.exercise,
    required this.onComplete,
    this.learningLanguage,
    this.autoPlay = false,
    this.reader,
    this.onExerciseStart,
    this.onExerciseComplete,
  });

  final Exercise exercise;
  final String? learningLanguage;
  final bool autoPlay;

  /// The handwriting reader; the app's by default.
  final HandwritingReader? reader;
  final VoidCallback onComplete;
  final void Function(Exercise exercise)? onExerciseStart;
  final void Function(Exercise exercise, ExerciseOutcome outcome, {int? hintCount, String? failureReason})?
      onExerciseComplete;

  static const checkKey = 'symbol-draw-check';
  static const skipKey = 'symbol-draw-skip';
  static const showKey = 'symbol-draw-show';
  static const undoKey = 'symbol-draw-undo';
  static const clearKey = 'symbol-draw-clear';
  static const gotItKey = 'symbol-draw-got-it';
  static const notYetKey = 'symbol-draw-not-yet';
  static const noteKey = 'symbol-draw-note';
  static const nextKey = 'symbol-draw-next';

  @override
  State<SymbolDrawExerciseWidget> createState() => _SymbolDrawExerciseWidgetState();
}

class _SymbolDrawExerciseWidgetState extends State<SymbolDrawExerciseWidget> {
  final DrawingPadController _pad = DrawingPadController();
  _Phase _phase = _Phase.drawing;
  bool _guideShown = false;
  int _failedChecks = 0;
  GlyphMask? _missed;
  String? _note;
  ExerciseOutcome? _outcome;

  /// The check's own verdict, under a "Mark as correct".
  ExerciseOutcome? _checked;
  double _side = 0;

  bool get _trace => widget.exercise.type == ExerciseType.symbolTrace;
  SymbolCard? get _card => widget.exercise.symbolTask?.card;
  HandwritingReader get _reader => widget.reader ?? MlKitHandwritingReader.instance;

  @override
  void initState() {
    super.initState();
    widget.onExerciseStart?.call(widget.exercise);
    _pad.addListener(_onInk);
    final card = _card;
    if (card != null && widget.autoPlay) {
      unawaited(SymbolAudioService.instance.play(card, learningLanguage: widget.learningLanguage ?? ''));
    }
    // The model is usually there by now (the lesson asked for it when it started).
    if (!_trace) unawaited(_reader.prepare(widget.learningLanguage ?? ''));
  }

  @override
  void dispose() {
    _pad.removeListener(_onInk);
    _pad.dispose();
    super.dispose();
  }

  void _onInk() {
    if (mounted) setState(() {});
  }

  void _finish(ExerciseOutcome outcome, {String? note}) {
    unawaited(AnswerSounds.play(correct: outcome != ExerciseOutcome.failed));
    setState(() {
      _phase = _Phase.done;
      _outcome = outcome;
      _checked = outcome;
      _note = note;
      _missed = null;
    });
    widget.onExerciseComplete?.call(widget.exercise, outcome);
  }

  ExerciseOutcome get _goodOutcome =>
      _guideShown || _failedChecks > 0 ? ExerciseOutcome.neededHints : ExerciseOutcome.succeeded;

  Future<void> _check() async {
    final card = _card;
    if (card == null || _phase != _Phase.drawing || _pad.isEmpty || _side <= 0) return;
    final l10n = AppLocalizations.of(context)!;
    final style = DefaultTextStyle.of(context).style;
    setState(() => _phase = _Phase.checking);
    if (_trace) {
      final glyph = await renderGlyphMask(card.symbol, padSize: _side, style: style);
      if (!mounted) return;
      final result = checkTrace(glyph, inkMask(_pad.strokes, padSize: _side, size: glyph.size));
      if (result.passed) return _finish(_goodOutcome, note: l10n.symbolDrawRight);
      setState(() {
        _phase = _Phase.drawing;
        _failedChecks++;
        _missed = result.missed;
        _note = result.stray > TraceResult.maxStray ? l10n.symbolTraceStray : l10n.symbolTraceMissed;
      });
      return;
    }
    final read = await _reader.read(widget.learningLanguage ?? '', _pad.strokes, padSize: _side);
    if (!mounted) return;
    final verdict = drawingVerdict(card, read);
    switch (verdict.read) {
      case DrawingRead.right:
        _finish(_goodOutcome, note: l10n.symbolDrawRight);
      case DrawingRead.wrong:
        _finish(ExerciseOutcome.failed, note: l10n.symbolDrawReadsAs(verdict.readAs ?? ''));
      case DrawingRead.unread:
        setState(() {
          _phase = _Phase.selfCheck;
          _note = l10n.symbolDrawSelfCheck;
        });
    }
  }

  void _toggleMarkedCorrect() {
    final checked = _checked;
    if (_phase != _Phase.done || checked != ExerciseOutcome.failed) return;
    final outcome = _outcome == ExerciseOutcome.failed ? ExerciseOutcome.succeeded : ExerciseOutcome.failed;
    setState(() => _outcome = outcome);
    widget.onExerciseComplete?.call(widget.exercise, outcome);
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    if (card == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final drawing = _phase == _Phase.drawing;
    final revealed = _phase == _Phase.selfCheck;
    final task = widget.exercise.symbolTask!;
    if (_phase == _Phase.done) {
      return SymbolExerciseFrame(
        prompt: null,
        body: Column(
          children: [
            if ((_note ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  _note!,
                  key: const ValueKey<String>(SymbolDrawExerciseWidget.noteKey),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: _outcome == ExerciseOutcome.failed ? scheme.error : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            Expanded(
              child: SymbolLessonCard(task: task, learningLanguage: widget.learningLanguage, answered: true),
            ),
          ],
        ),
        actions: KeyedSubtree(
          key: const ValueKey<String>(SymbolDrawExerciseWidget.nextKey),
          child: ExerciseEvaluationBottomActions(
            showMarkAsCorrect: _checked == ExerciseOutcome.failed,
            markAsCorrectVisible: _checked == ExerciseOutcome.failed,
            markAsCorrectInteractive: true,
            nextVisible: true,
            nextInteractive: true,
            markAsCorrectSelected: _checked == ExerciseOutcome.failed && _outcome != ExerciseOutcome.failed,
            onMarkAsCorrectPressed: _toggleMarkedCorrect,
            onNextPressed: widget.onComplete,
          ),
        ),
      );
    }
    return SymbolExerciseFrame(
      prompt: _trace ? l10n.symbolTracePrompt : l10n.symbolDrawPrompt,
      body: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  card.sound,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 12),
              SymbolSoundButton(card: card, learningLanguage: widget.learningLanguage),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Clear of the lesson's edge swipe on the left, and never larger than a hand reaches.
                final side = max(0.0, min(min(constraints.maxWidth - 64, constraints.maxHeight - 52), 340.0));
                _side = side;
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    DrawingPad(
                      controller: _pad,
                      side: side,
                      enabled: drawing,
                      guide: !revealed && (_trace || _guideShown) ? card.symbol : null,
                      answer: revealed ? card.symbol : null,
                      missed: drawing ? _missed : null,
                    ),
                    SizedBox(
                      height: 48,
                      width: side,
                      child: Row(
                        children: [
                          IconButton(
                            key: const ValueKey<String>(SymbolDrawExerciseWidget.undoKey),
                            tooltip: l10n.symbolDrawUndo,
                            onPressed: drawing && !_pad.isEmpty ? _pad.undo : null,
                            icon: const Icon(Icons.undo_rounded),
                          ),
                          IconButton(
                            key: const ValueKey<String>(SymbolDrawExerciseWidget.clearKey),
                            tooltip: l10n.symbolDrawClear,
                            onPressed: drawing && !_pad.isEmpty
                                ? () {
                                    _pad.clear();
                                    setState(() => _missed = null);
                                  }
                                : null,
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                          Expanded(
                            child: Text(
                              _note ?? '',
                              key: const ValueKey<String>(SymbolDrawExerciseWidget.noteKey),
                              textAlign: TextAlign.end,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: _outcome == ExerciseOutcome.failed || (drawing && _missed != null)
                                    ? scheme.error
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      actions: switch (_phase) {
        _Phase.selfCheck => Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey<String>(SymbolDrawExerciseWidget.notYetKey),
                  onPressed: () => _finish(ExerciseOutcome.failed),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: Text(l10n.symbolDrawNotYet),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const ValueKey<String>(SymbolDrawExerciseWidget.gotItKey),
                  onPressed: () => _finish(_goodOutcome),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: Text(l10n.symbolDrawGotIt),
                ),
              ),
            ],
          ),
        _ => Row(
            children: [
              TextButton(
                key: const ValueKey<String>(SymbolDrawExerciseWidget.skipKey),
                onPressed: drawing ? () => _finish(ExerciseOutcome.failed) : null,
                child: Text(l10n.symbolDrawSkip),
              ),
              if (!_trace)
                TextButton.icon(
                  key: const ValueKey<String>(SymbolDrawExerciseWidget.showKey),
                  onPressed: drawing && !_guideShown ? () => setState(() => _guideShown = true) : null,
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: Text(l10n.symbolDrawShow),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  key: const ValueKey<String>(SymbolDrawExerciseWidget.checkKey),
                  onPressed: drawing && !_pad.isEmpty ? () => unawaited(_check()) : null,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                  child: _phase == _Phase.checking
                      ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(l10n.symbolDrawCheck),
                ),
              ),
            ],
          ),
      },
    );
  }
}
