import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'language_lemma_widget.dart';

class SlidableLemmaWidget extends StatelessWidget {
  final DictionaryCard card;
  final String languageCode;
  final bool showDescription;
  final bool showExtraInfo;
  final VoidCallback? onRegenerate;
  final bool isRetrieving;
  final void Function(String audioUrl)? onAudioUrlUpdated;

  const SlidableLemmaWidget({
    super.key,
    required this.card,
    required this.languageCode,
    this.showDescription = true,
    this.showExtraInfo = true,
    this.onRegenerate,
    this.isRetrieving = false,
    this.onAudioUrlUpdated,
  });

  @override
  Widget build(BuildContext context) {
    return LanguageLemmaWidget(
      key: ValueKey('lemma_${card.id}'),
      card: card,
      languageCode: languageCode,
      showDescription: showDescription,
      showExtraInfo: showExtraInfo,
      onRegenerate: onRegenerate,
      isRetrieving: isRetrieving,
      onAudioUrlUpdated: onAudioUrlUpdated,
    );
  }
}
