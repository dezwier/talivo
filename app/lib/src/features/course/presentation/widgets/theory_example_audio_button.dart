import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/course/data/example_audio_service.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';

/// Whether the examples of a card in [learningLanguage] get speakers: the language has TTS in the
/// app's [LanguagesProvider] (watched, so the speakers come once the languages load). No language,
/// or no provider in the tree: none.
bool theoryExampleAudio(BuildContext context, String? learningLanguage) {
  final code = learningLanguage?.trim() ?? '';
  if (code.isEmpty) return false;
  try {
    return context.watch<LanguagesProvider>().hasTts(code);
  } on ProviderNotFoundException {
    return false;
  }
}

/// The speaker on an example on the back of a theory card, in the vocab card's look
/// (`LemmaAudioPlayer`): a tap asks for the example's clip and plays it; the icon dims while the
/// clip is made and played. A failure stays quiet. The button takes its taps, so tapping it never
/// turns the card.
class TheoryExampleAudioButton extends StatefulWidget {
  const TheoryExampleAudioButton({
    super.key,
    required this.cardId,
    required this.index,
    this.text = '',
    this.iconSize = 18,
  });

  final int cardId;
  final int index;

  /// The example's text: the clip's URL is remembered per card, example and text.
  final String text;
  final double iconSize;

  static ValueKey<String> keyFor(int index) => ValueKey<String>('theory-example-audio-$index');

  @override
  State<TheoryExampleAudioButton> createState() => _TheoryExampleAudioButtonState();
}

class _TheoryExampleAudioButtonState extends State<TheoryExampleAudioButton> {
  bool _busy = false;

  Future<void> _play() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await ExampleAudioService.instance.play(cardId: widget.cardId, index: widget.index, text: widget.text);
    } catch (e) {
      if (kDebugMode) debugPrint('TheoryExampleAudioButton: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface.withValues(alpha: _busy ? 0.35 : 0.7);
    return Semantics(
      button: true,
      label: 'Play audio',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _play,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(Icons.volume_up, size: widget.iconSize, color: color),
          ),
        ),
      ),
    );
  }
}
