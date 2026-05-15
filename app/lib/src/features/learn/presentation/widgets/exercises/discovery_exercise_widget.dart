import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:provider/provider.dart';

/// Discovery step: same turnable card as the Cards tab ([DictionaryItemWidget]).
class DiscoveryExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onLemmaAudioBackfilled;

  const DiscoveryExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onLemmaAudioBackfilled,
  });

  @override
  State<DiscoveryExerciseWidget> createState() =>
      _DiscoveryExerciseWidgetState();
}

class _DiscoveryExerciseWidgetState extends State<DiscoveryExerciseWidget> {
  static const double _nextButtonBottomOffset = 16;
  static const double _nextButtonExtraScrollMargin = 8;

  static void _addLanguageCode(List<String> out, String? raw) {
    final n = raw?.trim().toLowerCase();
    if (n == null || n.isEmpty) return;
    if (!out.contains(n)) out.add(n);
  }

  List<String> _languagesToShow(PairedDictionaryItem item) {
    final out = <String>[];
    _addLanguageCode(out, widget.nativeLanguage);
    _addLanguageCode(out, widget.learningLanguage);
    for (final card in item.cards) {
      _addLanguageCode(out, card.languageCode);
    }
    return out;
  }

  Map<String, bool> _languageVisibility(List<String> codes) {
    return {for (final c in codes) c: true};
  }

  double _scrollBottomPadding(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    return _nextButtonBottomOffset +
        kExerciseNextButtonHeight +
        mediaQuery.padding.bottom +
        _nextButtonExtraScrollMargin;
  }

  @override
  Widget build(BuildContext context) {
    final item =
        PairedDictionaryItem.tryFromWorkoutConcept(widget.exercise.concept);
    if (item == null) {
      return const Center(
        child: Text('Invalid concept data'),
      );
    }

    final languagesToShow = _languagesToShow(item);
    if (languagesToShow.isEmpty) {
      return const Center(
        child: Text('Invalid concept data'),
      );
    }

    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final languagesWithGender = languages
        .where((l) => l.hasGender)
        .map((l) => l.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = languages
        .where((l) => l.hasMultipleArticles)
        .map((l) => l.code.toLowerCase())
        .toSet();

    return LayoutBuilder(
      builder: (context, constraints) {
        final bottomPadding = _scrollBottomPadding(context);
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints:
                BoxConstraints(minHeight: constraints.maxHeight + bottomPadding),
            child: Padding(
              // Horizontal inset comes from [DictionaryItemWidget] (same as dictionary list).
              padding: EdgeInsets.fromLTRB(0, 8.0, 0, bottomPadding),
              child: Align(
                alignment: Alignment.topCenter,
                child: DictionaryItemWidget(
                  key: ValueKey<String>('discovery_${widget.exercise.id}'),
                  item: item,
                  sourceLanguageCode: widget.nativeLanguage,
                  targetLanguageCode: widget.learningLanguage,
                  languagesWithGender: languagesWithGender,
                  languagesWithMultipleArticles: languagesWithMultipleArticles,
                  languageVisibility: _languageVisibility(languagesToShow),
                  languagesToShow: languagesToShow,
                  allItems: [item],
                  showTopicIconsInCenteredMetadata: true,
                  showLongPressActions: false,
                  showActionButtons: false,
                  editEnabled: false,
                  editDisabledMessage: '',
                  onEditPressed: () {},
                  learnEnabled: false,
                  learnDisabledMessage: '',
                  onLearnPressed: () {},
                  reportEnabled: false,
                  reportDisabledMessage: '',
                  onReportPressed: () {},
                  autoPlayImmersionFaceAudio: widget.autoPlay,
                  onLemmaAudioUrlUpdated: widget.onLemmaAudioBackfilled == null
                      ? null
                      : (lemmaId, audioUrl) {
                          unawaited(
                            widget.onLemmaAudioBackfilled!(
                              lemmaId: lemmaId,
                              audioPath: audioUrl,
                            ),
                          );
                        },
                  useHubScrollableFaces: true,
                  flashcardFacePair: DictionaryFlashcardFacePair.learning,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
