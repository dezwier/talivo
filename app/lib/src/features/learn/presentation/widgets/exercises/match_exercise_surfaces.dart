import 'dart:async';

import 'package:flutter/material.dart';

import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_exercise_state_helper.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/text_utils.dart';

class MatchExerciseSkipView extends StatelessWidget {
  const MatchExerciseSkipView({
    super.key,
    required this.icon,
    required this.message,
    required this.onSkip,
  });

  final IconData icon;
  final String message;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 64,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(message, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: onSkip,
            child: const Text('Skip'),
          ),
        ],
      ),
    );
  }
}

class MatchScriptAwareText extends StatelessWidget {
  const MatchScriptAwareText({
    super.key,
    required this.lemma,
    required this.text,
    this.sessionLearningLanguageCode,
    this.sessionNativeLanguageCode,
    this.style,
  });

  final Map<String, dynamic> lemma;
  final String text;
  final String? sessionLearningLanguageCode;
  final String? sessionNativeLanguageCode;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final languageCode =
        (lemma['language_code'] as String? ?? '').toLowerCase();
    final meta = scriptMetaFromLemmaJson(lemma);
    final applySizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: languageCode,
      sessionLearningLanguageCode: sessionLearningLanguageCode,
      entryKind: entryKindFromLemmaJson(lemma),
    );
    final fontContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: sessionLearningLanguageCode,
      sessionNativeLanguageCode: sessionNativeLanguageCode,
    );
    return Text.rich(
      TextSpan(
        children: textSpansForSingleScriptPhrase(
          text,
          style ??
              Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.8),
                  ) ??
              TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.8),
              ),
          scriptName: meta.scriptName,
          // Always a description here: Elvish ones are drawn in Tengwar letters.
          scriptCode: proseScriptCode(languageCode, meta.scriptCode),
          learningFontSizeFromApi: meta.learningFontSize,
          applyDbScriptSizing: applySizing,
          learningFontSizingContext: fontContext,
        ),
      ),
      textHeightBehavior: kScriptAwareRichTextHeightBehavior,
      textAlign: TextAlign.center,
    );
  }
}

class MatchPromptImage extends StatelessWidget {
  const MatchPromptImage({super.key, required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 78.0, vertical: 24.0),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300, maxHeight: 300),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12.0)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12.0),
            child: AspectRatio(
              aspectRatio: 1.0,
              child: Image(
                image: ResizeImage(
                  CachedConceptImage(imageUrl),
                  width: 1024,
                  height: 1024,
                ),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: Icon(
                      Icons.broken_image,
                      size: 64,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.3),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MatchDescriptionAudioPrompt extends StatelessWidget {
  const MatchDescriptionAudioPrompt({
    super.key,
    required this.learningLemma,
    required this.conceptId,
    required this.autoPlay,
    this.sessionLearningLanguageCode,
    this.sessionNativeLanguageCode,
    this.onLemmaAudioBackfilled,
  });

  final Map<String, dynamic> learningLemma;
  final Object? conceptId;
  final bool autoPlay;
  final String? sessionLearningLanguageCode;
  final String? sessionNativeLanguageCode;
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onLemmaAudioBackfilled;

  @override
  Widget build(BuildContext context) {
    final description = normalizedDescriptionText(
      learningLemma['description'] as String?,
    );
    final audioPath = learningLemma['audio_path'] as String?;
    final lemmaId = learningLemma['id'] as int?;
    final term = learningLemma['translation'] as String? ?? 'Unknown';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18.0, horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (description != null && description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 18.0),
              child: MatchScriptAwareText(
                lemma: learningLemma,
                text: description,
                sessionLearningLanguageCode: sessionLearningLanguageCode,
                sessionNativeLanguageCode: sessionNativeLanguageCode,
              ),
            ),
          if (lemmaId != null)
            LemmaAudioPlayer(
              key: ValueKey('audio_${conceptId}_$lemmaId'),
              lemmaId: lemmaId,
              audioPath: audioPath,
              term: term,
              description: description,
              languageCode: (learningLemma['language_code'] as String? ?? '')
                  .toLowerCase(),
              useTermOverrideWhenGenerating: true,
              iconSize: 24.0,
              autoPlay: autoPlay,
              onAudioUrlUpdated: onLemmaAudioBackfilled == null
                  ? null
                  : (String url) {
                      unawaited(
                        onLemmaAudioBackfilled!(
                          lemmaId: lemmaId,
                          audioPath: url,
                        ),
                      );
                    },
            ),
        ],
      ),
    );
  }
}

class MatchImageOptionGrid extends StatelessWidget {
  const MatchImageOptionGrid({
    super.key,
    required this.concepts,
    required this.selectedIndex,
    required this.hasAnswered,
    required this.isCorrect,
    required this.exerciseConceptId,
    required this.onTap,
  });

  final List<Map<String, dynamic>> concepts;
  final int? selectedIndex;
  final bool hasAnswered;
  final bool isCorrect;
  final Object? exerciseConceptId;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.0,
        ),
        itemCount: concepts.length,
        itemBuilder: (context, index) {
          final concept = concepts[index];
          final imageUrl = resolveAssetUrl(concept['image_url'] as String?);
          final isSelected = selectedIndex == index;
          final isCorrectAnswer =
              exerciseIdsEqual(concept.conceptId, exerciseConceptId);

          Color? borderColor;
          if (hasAnswered) {
            if (isCorrect) {
              if (isCorrectAnswer) {
                borderColor = Colors.green;
              }
            } else if (isSelected) {
              borderColor = Colors.red;
            }
          } else if (isSelected) {
            borderColor = Theme.of(context).colorScheme.primary;
          }

          const double borderRadius = 12.0;
          const double borderWidth = 3.0;
          final bool hasBorder = borderColor != null;
          final double imageRadius =
              hasBorder ? borderRadius - borderWidth : borderRadius;

          return GestureDetector(
            onTap: () => onTap(index),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(borderRadius),
                border: Border.all(
                  color: borderColor ?? Colors.transparent,
                  width: hasBorder ? borderWidth : 0,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(imageRadius),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    imageUrl != null
                        ? Image(
                            image: ResizeImage(
                              CachedConceptImage(imageUrl),
                              width: 768,
                              height: 768,
                            ),
                            fit: BoxFit.cover,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                child: Icon(
                                  Icons.broken_image,
                                  size: 32,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.3),
                                ),
                              );
                            },
                          )
                        : Container(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            child: Icon(
                              Icons.image_outlined,
                              size: 32,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                    if (isSelected &&
                        (!hasAnswered || (hasAnswered && !isCorrect)))
                      Container(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withValues(alpha: 0.2),
                      ),
                    if (hasAnswered && isSelected)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: isCorrect
                                ? Colors.green.withValues(alpha: 0.8)
                                : Colors.red.withValues(alpha: 0.4),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isCorrect ? Icons.check : Icons.close,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class MatchAudioOptionGrid extends StatelessWidget {
  const MatchAudioOptionGrid({
    super.key,
    required this.concepts,
    required this.selectedIndex,
    required this.hasAnswered,
    required this.isCorrect,
    required this.exerciseConceptId,
    required this.onTap,
  });

  final List<Map<String, dynamic>> concepts;
  final int? selectedIndex;
  final bool hasAnswered;
  final bool isCorrect;
  final Object? exerciseConceptId;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 78.0),
      child: ListenableBuilder(
        listenable: LemmaAudioService.playingLemmaIdNotifier,
        builder: (context, _) {
          final playingLemmaId = LemmaAudioService.playingLemmaIdNotifier.value;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              crossAxisSpacing: 12.0,
              mainAxisSpacing: 12.0,
              childAspectRatio: 1.0,
            ),
            itemCount: concepts.length,
            itemBuilder: (context, index) {
              final concept = concepts[index];
              final learningLemma =
                  concept['learning_lemma'] as Map<String, dynamic>?;
              if (learningLemma == null) {
                return const SizedBox.shrink();
              }

              final lemmaId = learningLemma['id'] as int?;
              final isThisButtonPlaying =
                  lemmaId != null && playingLemmaId == lemmaId;
              final isSelected = selectedIndex == index;
              final isCorrectAnswer =
                  exerciseIdsEqual(concept.conceptId, exerciseConceptId);

              final defaultBorderColor =
                  Theme.of(context).colorScheme.outline.withValues(alpha: 0.2);
              final defaultBackgroundColor =
                  Theme.of(context).colorScheme.surface;

              late final Color borderColor;
              late final Color backgroundColor;
              if (hasAnswered) {
                if (isCorrect && isCorrectAnswer) {
                  borderColor = Colors.green;
                  backgroundColor = Colors.green.withValues(alpha: 0.1);
                } else if (!isCorrect && isSelected) {
                  borderColor = Colors.red;
                  backgroundColor = Colors.red.withValues(alpha: 0.1);
                } else {
                  borderColor = defaultBorderColor;
                  backgroundColor = defaultBackgroundColor;
                }
              } else if (isSelected) {
                borderColor = Theme.of(context).colorScheme.primary;
                backgroundColor =
                    Theme.of(context).colorScheme.primaryContainer;
              } else {
                borderColor = defaultBorderColor;
                backgroundColor = defaultBackgroundColor;
              }

              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: backgroundColor,
                  border: Border.all(
                    color: borderColor,
                    width: (hasAnswered &&
                            (isCorrectAnswer || (isSelected && !isCorrect)))
                        ? 2
                        : 1,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: (hasAnswered || isThisButtonPlaying)
                        ? null
                        : () => onTap(index),
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      children: [
                        Center(
                          child: Icon(
                            Icons.volume_up,
                            size: 24,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(
                                    alpha: isThisButtonPlaying ? 0.35 : 0.7),
                          ),
                        ),
                        if (hasAnswered && isSelected)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: isCorrect
                                    ? Colors.green.withValues(alpha: 0.9)
                                    : Colors.red.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.2),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Icon(
                                isCorrect ? Icons.check : Icons.close,
                                color: Colors.white,
                                size: 20,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
