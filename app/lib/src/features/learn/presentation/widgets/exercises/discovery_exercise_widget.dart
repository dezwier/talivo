import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/learn/data/discovery_audio_prefetch_service.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:provider/provider.dart';

/// Discovery step: same turnable card as the Cards tab ([DictionaryItemWidget]).
class DiscoveryExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final LessonScenario? lessonScenario;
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
    this.lessonScenario,
    this.autoPlay = false,
    required this.onComplete,
    this.onAudioBackfilled,
  });

  @override
  State<DiscoveryExerciseWidget> createState() => _DiscoveryExerciseWidgetState();
}

class _DiscoveryExerciseWidgetState extends State<DiscoveryExerciseWidget> {
  bool _hasAutoPlayed = false;
  bool _pendingAutoPlayAfterBackfill = false;
  int _autoPlayRequestToken = 0;
  final AudioPlayer _autoPlayAudioPlayer = AudioPlayer();
  bool _isAutoPlayRunning = false;
  static final Set<int> _prefetchedLemmaIds = <int>{};
  static final Set<int> _prefetchInFlightLemmaIds = <int>{};

  @override
  void didUpdateWidget(DiscoveryExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.exercise.id != oldWidget.exercise.id) {
      _hasAutoPlayed = false;
      _pendingAutoPlayAfterBackfill = false;
      _maybePrefetchMissingAudio();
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
    _maybePrefetchMissingAudio();
    _maybeAutoPlayCurrentLemma();
  }

  @override
  void dispose() {
    _autoPlayAudioPlayer.dispose();
    super.dispose();
  }

  Future<void> _maybePrefetchMissingAudio() async {
    if (widget.lessonScenario != LessonScenario.newCards) {
      return;
    }
    final learningLemma = widget.exercise.concept['learning_lemma'];
    if (learningLemma is! Map<String, dynamic>) {
      return;
    }
    final lemmaId = learningLemma['id'] as int?;
    if (lemmaId == null) {
      return;
    }
    final existingAudioPath = (learningLemma['audio_path'] as String?)?.trim();
    if (existingAudioPath != null && existingAudioPath.isNotEmpty) {
      _prefetchedLemmaIds.add(lemmaId);
      if (widget.onAudioBackfilled != null) {
        await widget.onAudioBackfilled!(
          lemmaId: lemmaId,
          audioPath: existingAudioPath,
        );
      }
      _maybeAutoPlayCurrentLemma();
      return;
    }
    if (_prefetchedLemmaIds.contains(lemmaId) ||
        _prefetchInFlightLemmaIds.contains(lemmaId)) {
      return;
    }

    _prefetchInFlightLemmaIds.add(lemmaId);
    try {
      final result = await DiscoveryAudioPrefetchService.prefetchForExercise(
        widget.exercise,
      );
      if (!mounted || result == null) return;
      _prefetchedLemmaIds.add(result.lemmaId);
      if (widget.onAudioBackfilled != null) {
        await widget.onAudioBackfilled!(
          lemmaId: result.lemmaId,
          audioPath: result.audioPath,
        );
      }
      if (mounted) {
        setState(() {
          _pendingAutoPlayAfterBackfill = true;
          _autoPlayRequestToken++;
        });
      }
      _maybeAutoPlayCurrentLemma(lemmaIdOverride: result.lemmaId);
    } finally {
      _prefetchInFlightLemmaIds.remove(lemmaId);
    }
  }

  void _maybeAutoPlayCurrentLemma({int? lemmaIdOverride}) {
    final shouldAutoPlayRequest = widget.autoPlay || _pendingAutoPlayAfterBackfill;
    if (!shouldAutoPlayRequest || _isAutoPlayRunning || _hasAutoPlayed) {
      return;
    }

    final learningLemma = widget.exercise.concept['learning_lemma'];
    if (learningLemma is! Map<String, dynamic>) return;
    final lemmaId = lemmaIdOverride ?? (learningLemma['id'] as int?);
    if (lemmaId == null) return;

    final audioPath = (learningLemma['audio_path'] as String?)?.trim();
    if ((audioPath == null || audioPath.isEmpty) && lemmaIdOverride == null) {
      // Wait for backfill completion; _maybePrefetchMissingAudio will retry.
      return;
    }

    _isAutoPlayRunning = true;
    _hasAutoPlayed = true;
    _pendingAutoPlayAfterBackfill = false;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (!mounted) return;
        if (!LemmaAudioService.tryAcquirePlay(lemmaId)) return;
        await _autoPlayAudioPlayer.play(
          UrlSource(
            LemmaAudioService.getPlaybackUrl(lemmaId),
            mimeType: LemmaAudioService.lemmaAudioMimeType,
          ),
        );
        _autoPlayAudioPlayer.onPlayerComplete.first.then((_) {
          LemmaAudioService.releasePlay(lemmaId);
        });
      } catch (_) {
        LemmaAudioService.releasePlay(lemmaId);
      } finally {
        _isAutoPlayRunning = false;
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
                  key: ValueKey<String>(
                    'discovery_${widget.exercise.id}_$_autoPlayRequestToken',
                  ),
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
