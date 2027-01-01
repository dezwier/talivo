import 'dart:async';

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// [step]'s card to read: the lesson's flip card, front (the rule) and back (the examples), or with
/// [test] its question first, as in a lesson. Nothing is recorded; cards are learned in lessons.
/// The card is loaded here unless it is given ([card]); one kept on the device shows meanwhile
/// ([keptCard]). Shown over the screen it was opened on (a
/// TheoryCardOverlay), keyed by the step so another card loads afresh.
class TheoryCardPreview extends StatefulWidget {
  const TheoryCardPreview({
    super.key,
    required this.step,
    this.card,
    this.test = false,
    this.service = const CourseService(),
    this.keptCard,
    this.learningLanguage,
    this.padding = const EdgeInsets.fromLTRB(0, 8, 0, 24),
  });

  final CourseStep step;

  /// The step's card when the screen already has it.
  final TheoryCard? card;

  /// The card opens on its question (when it has one) and turns to the rule once answered.
  final bool test;
  final CourseService service;

  /// The card of an id on the device: it shows at once, until the API's comes (in a [test] one with a
  /// question stays).
  final Future<TheoryCard?> Function(int id)? keptCard;

  /// The board's learning language (the examples' speakers, [TheoryFlipCard.learningLanguage]).
  final String? learningLanguage;

  /// Around the card, inside the bottom safe area.
  final EdgeInsets padding;

  static const loadingKey = 'theory-preview-loading';
  static const unavailableKey = 'theory-preview-unavailable';
  static const failedKey = 'theory-preview-failed';

  @override
  State<TheoryCardPreview> createState() => _TheoryCardPreviewState();
}

enum _Stage { loading, card, unavailable, failed }

class _TheoryCardPreviewState extends State<TheoryCardPreview> {
  late _Stage _stage = widget.card == null ? _Stage.loading : _Stage.card;
  late TheoryCard? _card = widget.card;

  @override
  void initState() {
    super.initState();
    if (_card == null) unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(LemmaAudioService.stop()); // an example still playing or being made
    super.dispose();
  }

  Future<void> _load() async {
    if (!widget.step.hasCard) {
      setState(() => _stage = _Stage.unavailable);
      return;
    }
    if (_stage != _Stage.loading) setState(() => _stage = _Stage.loading);
    final kept = await widget.keptCard?.call(widget.step.id);
    if (!mounted) return;
    if (kept != null) _show(kept, _Stage.card);
    try {
      final card = await widget.service.card(widget.step.id);
      if (!mounted) return;
      if (kept == null) {
        _show(card, card == null ? _Stage.unavailable : _Stage.card);
      } else if (card != null && (!widget.test || kept.question == null)) {
        _show(card, _Stage.card);
      }
    } catch (_) {
      if (mounted && kept == null) _show(null, _Stage.failed);
    }
  }

  void _show(TheoryCard? card, _Stage stage) => setState(() {
        _card = card;
        _stage = stage;
      });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final card = _card;
    return SafeArea(
      top: false,
      child: Padding(
        padding: widget.padding,
        child: switch (_stage) {
          _Stage.loading => const _CardPlaceholder(),
          _Stage.card when card != null => TheoryFlipCard(
              card: card,
              quiz: widget.test && card.question != null,
              learningLanguage: widget.learningLanguage,
            ),
          _Stage.failed => _Note(
              key: const ValueKey<String>(TheoryCardPreview.failedKey),
              icon: Icons.cloud_off_rounded,
              text: l10n.theoryCardLoadFailed,
              action: OutlinedButton(onPressed: () => unawaited(_load()), child: Text(l10n.commonRetry)),
            ),
          _ => _Note(
              key: const ValueKey<String>(TheoryCardPreview.unavailableKey),
              icon: Icons.hourglass_empty_rounded,
              text: l10n.theoryCardComingSoon,
            ),
        },
      ),
    );
  }
}

/// The card's size while it loads, pulsing.
class _CardPlaceholder extends StatelessWidget {
  const _CardPlaceholder();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          key: const ValueKey<String>(TheoryCardPreview.loadingKey),
          width: dictionaryCardContentWidth(constraints.maxWidth),
          height: constraints.maxHeight,
          child: LearnPulsingPlaceholder(
            builder: (context, fill) => DecoratedBox(
              decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // On the card's surface, so it reads over a dimmed screen too.
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(color: theme.colorScheme.surface, borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(height: 12),
                Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                if (action != null) ...[const SizedBox(height: 16), action!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
