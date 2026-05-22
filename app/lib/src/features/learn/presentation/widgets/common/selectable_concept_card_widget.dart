import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/utils/language_emoji.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/text_utils.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_text_helpers.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';

/// Display mode for the selectable concept card
enum CardDisplayMode {
  /// Show phrase (term + IPA)
  phrase,

  /// Show description text
  description,
}

/// A selectable card widget for concept options in exercises
/// Inspired by the topic drawer styling pattern
/// Shows title and IPA in an elegant layout, autoplays audio when selected
class SelectableConceptCardWidget extends StatefulWidget {
  final Map<String, dynamic> learningLemma;
  final Map<String, dynamic>? nativeLemma;
  final dynamic conceptId;
  final bool isSelected;
  final bool isCorrectAnswer;
  final bool hasAnswered;
  final bool isCorrect;
  final VoidCallback onTap;
  final VoidCallback? onPlaybackComplete;
  final CardDisplayMode displayMode;
  final bool autoPlay;

  /// When set, script font multipliers apply only if [learningLemma] matches this code.
  final String? sessionLearningLanguageCode;

  /// When audio is first confirmed via playback, notifies lesson to backfill [audio_path] in memory.
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onLemmaAudioBackfilled;

  const SelectableConceptCardWidget({
    super.key,
    required this.learningLemma,
    this.nativeLemma,
    this.conceptId,
    required this.isSelected,
    required this.isCorrectAnswer,
    required this.hasAnswered,
    required this.isCorrect,
    required this.onTap,
    this.onPlaybackComplete,
    this.displayMode = CardDisplayMode.phrase,
    this.autoPlay = true,
    this.sessionLearningLanguageCode,
    this.onLemmaAudioBackfilled,
  });

  @override
  State<SelectableConceptCardWidget> createState() =>
      _SelectableConceptCardWidgetState();
}

class _SelectableConceptCardWidgetState
    extends State<SelectableConceptCardWidget> {
  bool _hasAutoPlayed = false;

  @override
  void didUpdateWidget(SelectableConceptCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoPlay &&
        widget.isSelected &&
        !oldWidget.isSelected &&
        !_hasAutoPlayed) {
      _hasAutoPlayed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _playAudio();
      });
    }
    if (!widget.isSelected && oldWidget.isSelected) {
      _hasAutoPlayed = false;
    }
  }

  Future<void> _playAudio() async {
    final learningLemmaId = widget.learningLemma['id'] as int?;
    if (learningLemmaId == null) return;
    if (LemmaAudioService.isLemmaCurrentlyPlaying(learningLemmaId)) return;

    try {
      await LemmaAudioService.playLemma(
        lemmaId: learningLemmaId,
        audioPath: widget.learningLemma['audio_path'] as String?,
        onAudioBackfilled: (url) {
          final backfill = widget.onLemmaAudioBackfilled;
          if (backfill != null) {
            unawaited(backfill(lemmaId: learningLemmaId, audioPath: url));
          }
        },
      );
      if (mounted) widget.onPlaybackComplete?.call();
    } catch (_) {
      // Fail silently here — option cards autoplay on selection and a snackbar
      // would compete with the exercise feedback.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Extract data from learning lemma
    final learningTerm =
        widget.learningLemma['translation'] as String? ?? 'Unknown';
    final learningDescription = normalizedDescriptionText(
      widget.learningLemma['description'] as String?,
    );
    final learningLanguageCode =
        (widget.learningLemma['language_code'] as String? ?? '').toLowerCase();
    final learningScriptMeta = scriptMetaFromLemmaJson(widget.learningLemma);
    final applyLearningScriptSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.sessionLearningLanguageCode,
      entryKind: entryKindFromLemmaJson(widget.learningLemma),
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.sessionLearningLanguageCode,
      sessionNativeLanguageCode:
          context.read<AuthProvider?>()?.currentUser?.langNative,
    );
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final grammarVisibility = dictionaryLemmaGrammarVisibilityForLanguage(
      learningLanguageCode,
      languages,
    );
    final learningIpaMetadataLine = lemmaJsonIpaAndWordMetadataLine(
      widget.learningLemma,
      showGender: grammarVisibility.showGender,
      showArticle: grammarVisibility.showArticle,
    );

    // Determine border color based on state
    Color borderColor;
    Color backgroundColor;

    // Default state - subtle border like topic drawer (applies to all unselected cards)
    final defaultBorderColor =
        Theme.of(context).colorScheme.outline.withValues(alpha: 0.2);
    final defaultBackgroundColor = Theme.of(context).colorScheme.surface;

    if (widget.hasAnswered) {
      if (widget.isCorrect) {
        // After correct answer, only highlight the correct one
        if (widget.isCorrectAnswer) {
          borderColor = Colors.green;
          backgroundColor = Colors.green.withValues(alpha: 0.1);
        } else {
          // Keep default style for other cards
          borderColor = defaultBorderColor;
          backgroundColor = defaultBackgroundColor;
        }
      } else {
        // After wrong answer, only show red on selected wrong one
        if (widget.isSelected) {
          borderColor = Colors.red;
          backgroundColor = Colors.red.withValues(alpha: 0.1);
        } else {
          // Keep default style for other cards
          borderColor = defaultBorderColor;
          backgroundColor = defaultBackgroundColor;
        }
      }
    } else if (widget.isSelected) {
      // Before answering, show primary color for selected
      borderColor = Theme.of(context).colorScheme.primary;
      backgroundColor = Theme.of(context).colorScheme.primaryContainer;
    } else {
      // Default state - subtle border like topic drawer
      borderColor = defaultBorderColor;
      backgroundColor = defaultBackgroundColor;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: SizedBox(
        width: double.infinity,
        child: ListenableBuilder(
          listenable: LemmaAudioService.playingLemmaIdNotifier,
          builder: (context, _) {
            final audioBusy =
                LemmaAudioService.playingLemmaIdNotifier.value != null;
            return InkWell(
              onTap: audioBusy ? null : widget.onTap,
              borderRadius: BorderRadius.circular(12),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: backgroundColor,
                  border: Border.all(
                    color: borderColor,
                    width: widget.isSelected ||
                            (widget.hasAnswered &&
                                (widget.isCorrectAnswer ||
                                    (widget.isSelected && !widget.isCorrect)))
                        ? 2
                        : 1,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  children: [
                    // Content
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 16.0, horizontal: 20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (widget.displayMode == CardDisplayMode.phrase) ...[
                            // Phrase mode: Title with flag inline at start
                            Text.rich(
                              TextSpan(
                                children: [
                                  // Flag emoji at start
                                  TextSpan(
                                    text:
                                        '${LanguageEmoji.getEmoji(learningLanguageCode)} ',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: widget.isSelected &&
                                                  !widget.hasAnswered
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onPrimaryContainer
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                        ),
                                  ),
                                  // Title: Elvish = Tengwar only; else Latin. IPA stays IPA.
                                  ...textSpansForSingleScriptPhrase(
                                    learningLanguageCode == 'ev'
                                        ? transcribeToTengwar(learningTerm)
                                        : learningTerm,
                                    Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                              fontFamily:
                                                  learningLanguageCode == 'ev'
                                                      ? 'TengwarAnnatar'
                                                      : null,
                                              color: widget.isSelected &&
                                                      !widget.hasAnswered
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .onPrimaryContainer
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .onSurface,
                                            ) ??
                                        TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: widget.isSelected &&
                                                  !widget.hasAnswered
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onPrimaryContainer
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                        ),
                                    scriptName: learningScriptMeta.scriptName,
                                    scriptCode: learningScriptMeta.scriptCode,
                                    learningFontSizeFromApi:
                                        learningScriptMeta.learningFontSize,
                                    useTengwarFont:
                                        learningLanguageCode == 'ev',
                                    applyDbScriptSizing:
                                        applyLearningScriptSizing,
                                    learningFontSizingContext:
                                        learningFontSizingContext,
                                  ),
                                ],
                              ),
                              textHeightBehavior:
                                  kScriptAwareRichTextHeightBehavior,
                              textAlign: TextAlign.left,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (learningIpaMetadataLine != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                learningIpaMetadataLine,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: AppTypography.scaleFontSize(13),
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.7),
                                    ),
                              ),
                            ],
                          ] else ...[
                            // Description mode: Flag emoji + description text
                            Text.rich(
                              TextSpan(
                                children: [
                                  // Flag emoji at start
                                  TextSpan(
                                    text:
                                        '${LanguageEmoji.getEmoji(learningLanguageCode)} ',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: widget.isSelected &&
                                                  !widget.hasAnswered
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onPrimaryContainer
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                        ),
                                  ),
                                  // Description: Elvish = Tengwar only; else Latin
                                  ...textSpansForSingleScriptPhrase(
                                    learningLanguageCode == 'ev'
                                        ? transcribeToTengwar(
                                            learningDescription ?? '')
                                        : (learningDescription ??
                                            'No description'),
                                    Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              fontFamily:
                                                  learningLanguageCode == 'ev'
                                                      ? 'TengwarAnnatar'
                                                      : null,
                                              color: widget.isSelected &&
                                                      !widget.hasAnswered
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .onPrimaryContainer
                                                  : Theme.of(context)
                                                      .colorScheme
                                                      .onSurface,
                                            ) ??
                                        TextStyle(
                                          color: widget.isSelected &&
                                                  !widget.hasAnswered
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onPrimaryContainer
                                              : Theme.of(context)
                                                  .colorScheme
                                                  .onSurface,
                                        ),
                                    scriptName: learningScriptMeta.scriptName,
                                    scriptCode: learningScriptMeta.scriptCode,
                                    learningFontSizeFromApi:
                                        learningScriptMeta.learningFontSize,
                                    useTengwarFont:
                                        learningLanguageCode == 'ev',
                                    applyDbScriptSizing:
                                        applyLearningScriptSizing,
                                    learningFontSizingContext:
                                        learningFontSizingContext,
                                  ),
                                ],
                              ),
                              textHeightBehavior:
                                  kScriptAwareRichTextHeightBehavior,
                              textAlign: TextAlign.left,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Feedback icon (green for correct, red for incorrect)
                    if (widget.hasAnswered && widget.isSelected)
                      Positioned(
                        right: 12,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: widget.isCorrect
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
                            widget.isCorrect ? Icons.check : Icons.close,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
