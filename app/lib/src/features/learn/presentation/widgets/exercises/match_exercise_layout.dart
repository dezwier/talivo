import 'package:flutter/material.dart';

/// Visual and scoring differences among the six match exercises.
enum MatchExerciseLayout {
  phraseDescription,
  descriptionPhrase,
  infoImage,
  imageInfo,
  audioImage,
  imageAudio,
}

enum MatchPromptKind {
  phraseCard,
  descriptionText,
  fullCard,
  image,
  descriptionAudio,
}

enum MatchOptionsKind {
  descriptionCards,
  phraseCards,
  fullCards,
  imageGrid,
  audioGrid,
}

enum MatchCompleteMode {
  shortDelay,
  waitForAudio,
}

enum MatchSkipSequence {
  optionsThenLemma,
  lemmaDescriptionThenOptions,
  imageThenOptions,
}

bool matchConceptHasDescription(Map<String, dynamic> concept) {
  final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
  final description = learningLemma?['description'] as String?;
  return description != null && description.isNotEmpty;
}

bool matchConceptHasImage(Map<String, dynamic> concept) {
  final imageUrl = concept['image_url'] as String?;
  return imageUrl != null && imageUrl.isNotEmpty;
}

/// Layout-specific knobs for [MatchExerciseWidget].
class MatchExerciseSpec {
  const MatchExerciseSpec({
    required this.prompt,
    required this.options,
    required this.complete,
    required this.evaluateOnTap,
    required this.trackAutoPlay,
    required this.skipSequence,
    required this.emptyOptionsIcon,
    required this.emptyOptionsMessage,
    this.optionPredicate,
    this.emptyPromptIcon,
    this.emptyPromptMessage,
  });

  final MatchPromptKind prompt;
  final MatchOptionsKind options;
  final MatchCompleteMode complete;
  final bool evaluateOnTap;
  final bool trackAutoPlay;
  final MatchSkipSequence skipSequence;
  final bool Function(Map<String, dynamic> concept)? optionPredicate;
  final IconData emptyOptionsIcon;
  final String emptyOptionsMessage;
  final IconData? emptyPromptIcon;
  final String? emptyPromptMessage;

  static MatchExerciseSpec of(MatchExerciseLayout layout) {
    switch (layout) {
      case MatchExerciseLayout.phraseDescription:
        return const MatchExerciseSpec(
          prompt: MatchPromptKind.phraseCard,
          options: MatchOptionsKind.descriptionCards,
          complete: MatchCompleteMode.shortDelay,
          evaluateOnTap: true,
          trackAutoPlay: true,
          skipSequence: MatchSkipSequence.optionsThenLemma,
          optionPredicate: matchConceptHasDescription,
          emptyOptionsIcon: Icons.description_outlined,
          emptyOptionsMessage: 'No concepts with descriptions available',
        );
      case MatchExerciseLayout.descriptionPhrase:
        return const MatchExerciseSpec(
          prompt: MatchPromptKind.descriptionText,
          options: MatchOptionsKind.phraseCards,
          complete: MatchCompleteMode.waitForAudio,
          evaluateOnTap: true,
          trackAutoPlay: false,
          skipSequence: MatchSkipSequence.lemmaDescriptionThenOptions,
          emptyOptionsIcon: Icons.info_outline,
          emptyOptionsMessage: 'No concepts available',
          emptyPromptIcon: Icons.description_outlined,
          emptyPromptMessage: 'No description available for this concept',
        );
      case MatchExerciseLayout.infoImage:
        return const MatchExerciseSpec(
          prompt: MatchPromptKind.fullCard,
          options: MatchOptionsKind.imageGrid,
          complete: MatchCompleteMode.shortDelay,
          evaluateOnTap: true,
          trackAutoPlay: true,
          skipSequence: MatchSkipSequence.optionsThenLemma,
          optionPredicate: matchConceptHasImage,
          emptyOptionsIcon: Icons.image_not_supported,
          emptyOptionsMessage: 'No concepts with images available',
        );
      case MatchExerciseLayout.imageInfo:
        return const MatchExerciseSpec(
          prompt: MatchPromptKind.image,
          options: MatchOptionsKind.fullCards,
          complete: MatchCompleteMode.waitForAudio,
          evaluateOnTap: true,
          trackAutoPlay: false,
          skipSequence: MatchSkipSequence.imageThenOptions,
          emptyOptionsIcon: Icons.info_outline,
          emptyOptionsMessage: 'No concepts available',
          emptyPromptIcon: Icons.image_not_supported,
          emptyPromptMessage: 'No image available for this concept',
        );
      case MatchExerciseLayout.audioImage:
        return const MatchExerciseSpec(
          prompt: MatchPromptKind.descriptionAudio,
          options: MatchOptionsKind.imageGrid,
          complete: MatchCompleteMode.shortDelay,
          evaluateOnTap: true,
          trackAutoPlay: true,
          skipSequence: MatchSkipSequence.optionsThenLemma,
          optionPredicate: matchConceptHasImage,
          emptyOptionsIcon: Icons.image_not_supported,
          emptyOptionsMessage: 'No concepts with images available',
        );
      case MatchExerciseLayout.imageAudio:
        return const MatchExerciseSpec(
          prompt: MatchPromptKind.image,
          options: MatchOptionsKind.audioGrid,
          complete: MatchCompleteMode.shortDelay,
          evaluateOnTap: false,
          trackAutoPlay: false,
          skipSequence: MatchSkipSequence.imageThenOptions,
          emptyOptionsIcon: Icons.info_outline,
          emptyOptionsMessage: 'No concepts available',
          emptyPromptIcon: Icons.image_not_supported,
          emptyPromptMessage: 'No image available for this concept',
        );
    }
  }
}
