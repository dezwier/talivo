import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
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
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onAudioBackfilled;

  const DiscoveryExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onAudioBackfilled,
  });

  @override
  State<DiscoveryExerciseWidget> createState() => _DiscoveryExerciseWidgetState();
}

class _DiscoveryExerciseWidgetState extends State<DiscoveryExerciseWidget> {
  bool _hasAutoPlayed = false;
  final AudioPlayer _autoPlayAudioPlayer = AudioPlayer();
  bool _isAutoPlayRunning = false;

  @override
  void didUpdateWidget(DiscoveryExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.exercise.id != oldWidget.exercise.id) {
      _hasAutoPlayed = false;
      _maybeAutoPlayCurrentLemma();
    }
    if (widget.autoPlay && !oldWidget.autoPlay) {
      _hasAutoPlayed = false;
      _maybeAutoPlayCurrentLemma();
    }
  }

  @override
  void initState() {
    super.initState();
    _maybeAutoPlayCurrentLemma();
  }

  @override
  void dispose() {
    _autoPlayAudioPlayer.dispose();
    super.dispose();
  }

  Future<void> _maybeAutoPlayCurrentLemma() async {
    if (!widget.autoPlay || _isAutoPlayRunning || _hasAutoPlayed) {
      return;
    }

    final learningLemma = widget.exercise.concept['learning_lemma'];
    if (learningLemma is! Map<String, dynamic>) return;
    final lemmaId = learningLemma['id'] as int?;
    if (lemmaId == null) return;

    final trimmedPath = (learningLemma['audio_path'] as String?)?.trim();
    final hadPath = trimmedPath != null && trimmedPath.isNotEmpty;

    _isAutoPlayRunning = true;
    _hasAutoPlayed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        final ok = await LemmaAudioService.playLemma(
          player: _autoPlayAudioPlayer,
          lemmaId: lemmaId,
          hasKnownAudioPath: hadPath,
          term: learningLemma['translation'] as String?,
          description: learningLemma['description'] as String?,
          languageCode: learningLemma['language_code'] as String?,
          useTermOverrideWhenGenerating: true,
          onPlayStart: () {
            if (!hadPath && widget.onAudioBackfilled != null) {
              unawaited(
                widget.onAudioBackfilled!(
                  lemmaId: lemmaId,
                  audioPath:
                      LemmaAudioService.canonicalAudioPathForLemma(lemmaId),
                ),
              );
            }
          },
          onPlaybackComplete: () {},
        );
        if (!ok && kDebugMode) {
          debugPrint(
            'DiscoveryExerciseWidget: autoplay failed for lemma $lemmaId',
          );
        }
      } finally {
        if (mounted) {
          setState(() => _isAutoPlayRunning = false);
        } else {
          _isAutoPlayRunning = false;
        }
      }
    });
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
                  autoPlayImmersionFaceAudio: false,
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
