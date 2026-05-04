import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:provider/provider.dart';

/// Discovery step: same turnable card as the Cards tab ([DictionaryItemWidget]).
class DiscoveryExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;

  const DiscoveryExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
  });

  @override
  State<DiscoveryExerciseWidget> createState() => _DiscoveryExerciseWidgetState();
}

class _DiscoveryExerciseWidgetState extends State<DiscoveryExerciseWidget> {
  bool _hasAutoPlayed = false;

  @override
  void didUpdateWidget(DiscoveryExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.exercise.id != oldWidget.exercise.id) {
      _hasAutoPlayed = false;
    }
    if (widget.autoPlay && !oldWidget.autoPlay) {
      _hasAutoPlayed = false;
    }
  }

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

  @override
  Widget build(BuildContext context) {
    final item = PairedDictionaryItem.tryFromWorkoutConcept(widget.exercise.concept);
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

    final shouldAutoPlay = widget.autoPlay && !_hasAutoPlayed;
    if (shouldAutoPlay) {
      _hasAutoPlayed = true;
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
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 0.0),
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
                  autoPlayImmersionFaceAudio: shouldAutoPlay,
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
