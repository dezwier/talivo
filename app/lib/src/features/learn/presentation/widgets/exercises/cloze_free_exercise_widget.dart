import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/utils/cloze_evaluation.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';

/// Intent for Next button action
class _ClozeFreeNextButtonIntent extends Intent {
  const _ClozeFreeNextButtonIntent();
}

/// Widget that displays a Cloze Free Exercise.
/// User types the full sentence in one text field; on Next: evaluate, show user vs correct, autoplay audio, then auto-advance.
class ClozeFreeExerciseWidget extends StatefulWidget {
  final Exercise exercise;
  final String? nativeLanguage;
  final String? learningLanguage;
  final bool autoPlay;
  final VoidCallback onComplete;
  final Function(Exercise exercise)? onExerciseStart;
  final Function(Exercise exercise, ExerciseOutcome outcome,
      {int? hintCount, String? failureReason})? onExerciseComplete;

  const ClozeFreeExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
  });

  @override
  State<ClozeFreeExerciseWidget> createState() =>
      _ClozeFreeExerciseWidgetState();
}

class _ClozeFreeExerciseWidgetState extends State<ClozeFreeExerciseWidget>
    with WidgetsBindingObserver {
  String _originalPhrase = '';
  final TextEditingController _inputController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _textFieldKey = GlobalKey();
  bool _hasAnswered = false;
  bool _waitingForAudio = false;
  bool _isEvaluated = false;
  bool _isCorrect = false;
  bool _hasRedLetters = false;
  bool _hasStartedTracking = false;
  bool _outcomeReported = false;

  dynamic _getConceptId(Map<String, dynamic> concept) {
    return concept['id'] ?? concept['concept_id'];
  }

  dynamic _getLearningScriptIdentity(Map<String, dynamic> concept) {
    final learningLemma = concept['learning_lemma'] as Map<String, dynamic>?;
    if (learningLemma == null) return null;
    return learningLemma['script_id'] ?? learningLemma['id'];
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _inputFocusNode.addListener(_handleInputFocusChange);
    _resetState();
    _startTracking();
  }

  @override
  void didUpdateWidget(ClozeFreeExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldConceptId = _getConceptId(oldWidget.exercise.concept);
    final newConceptId = _getConceptId(widget.exercise.concept);
    final oldScriptIdentity =
        _getLearningScriptIdentity(oldWidget.exercise.concept);
    final newScriptIdentity =
        _getLearningScriptIdentity(widget.exercise.concept);
    if (oldWidget.exercise.id != widget.exercise.id ||
        oldConceptId != newConceptId ||
        oldScriptIdentity != newScriptIdentity) {
      _resetState();
      _startTracking();
    }
  }

  void _startTracking() {
    if (!_hasStartedTracking && widget.onExerciseStart != null) {
      _hasStartedTracking = true;
      widget.onExerciseStart!(widget.exercise);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _inputFocusNode.removeListener(_handleInputFocusChange);
    _inputController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (_inputFocusNode.hasFocus) {
      _ensureInputFieldVisible();
    }
  }

  void _handleInputFocusChange() {
    if (_inputFocusNode.hasFocus) {
      _ensureInputFieldVisible();
    }
  }

  void _ensureInputFieldVisible() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_inputFocusNode.hasFocus) return;
      final fieldContext = _textFieldKey.currentContext;
      if (fieldContext == null) return;
      Scrollable.ensureVisible(
        fieldContext,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        alignment: 0.2,
      );
    });
  }

  void _resetState() {
    _initializePhrase();
    final imageUrl = widget.exercise.concept['image_url'] as String?;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      unawaited(ConceptImageCache.getImageBytes(imageUrl));
    }
    if (mounted) {
      setState(() {
        _hasAnswered = false;
        _waitingForAudio = false;
        _hasStartedTracking = false;
        _isEvaluated = false;
        _hasRedLetters = false;
        _outcomeReported = false;
      });
    } else {
      _hasAnswered = false;
      _waitingForAudio = false;
      _hasStartedTracking = false;
      _isEvaluated = false;
      _hasRedLetters = false;
      _outcomeReported = false;
    }
  }

  void _initializePhrase() {
    final exerciseConcept = widget.exercise.concept;
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;

    if (learningLemma == null) {
      _originalPhrase = '';
      return;
    }

    final phrase = learningLemma['translation'] as String? ?? '';
    _originalPhrase = phrase.trim();
  }

  String? _getImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl =
        imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  String _humanizeScriptCode(String scriptCode) {
    return scriptCode
        .split('_')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase() + part.substring(1))
        .join(' ');
  }

  String? _buildScriptHint(Map<String, dynamic>? learningLemma) {
    if (learningLemma == null) return null;
    final scriptCount = learningLemma['language_script_count'] as int?;
    if (scriptCount != null && scriptCount < 2) return null;
    final scriptName = (learningLemma['script_name'] as String?)?.trim();
    if (scriptName != null && scriptName.isNotEmpty) {
      return 'Script: $scriptName';
    }
    final scriptCode = (learningLemma['script_code'] as String?)?.trim();
    if (scriptCode == null || scriptCode.isEmpty) return null;
    return 'Script: ${_humanizeScriptCode(scriptCode)}';
  }

  /// Split phrase into words (with trailing punctuation kept for display).
  List<String> _splitWords(String phrase) {
    final parts =
        phrase.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return parts.toList();
  }

  static void _addLanguageCode(List<String> out, String? raw) {
    final normalized = raw?.trim().toLowerCase();
    if (normalized == null || normalized.isEmpty) return;
    if (!out.contains(normalized)) out.add(normalized);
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
    return {for (final code in codes) code: true};
  }

  DictionaryItemEvaluationLayout get _evaluationLayout =>
      _originalPhrase.trim().contains(' ')
          ? DictionaryItemEvaluationLayout.stacked
          : DictionaryItemEvaluationLayout.sideBySide;

  void _evaluateAndComplete() {
    if (_isEvaluated || _hasAnswered || _waitingForAudio) return;

    final userText = _inputController.text.trim();
    final normalizedUser = normalizeClozeText(userText);
    final normalizedExpected = normalizeClozeText(_originalPhrase);
    _isCorrect = normalizedUser == normalizedExpected;

    setState(() {
      _isEvaluated = true;
      _hasRedLetters = false;
    });

    if (!_isCorrect) {
      final userWords = _splitWords(userText);
      final expectedWords = _splitWords(_originalPhrase);
      for (int i = 0; i < userWords.length; i++) {
        final expectedWord = i < expectedWords.length ? expectedWords[i] : '';
        final colors = getClozeLetterColors(userWords[i], expectedWord);
        if (colors.any((c) => c == Colors.red)) {
          _hasRedLetters = true;
          break;
        }
      }
      if (userWords.length != expectedWords.length) {
        _hasRedLetters = true;
      }
      setState(() {});
    }

    _handleComplete();
  }

  void _handleComplete() {
    if (_hasAnswered || _waitingForAudio) return;

    setState(() {
      _hasAnswered = true;
      _waitingForAudio = true;
    });

    if (!_hasRedLetters) {
      _outcomeReported = true;
      widget.onExerciseComplete?.call(
        widget.exercise,
        ExerciseOutcome.succeeded,
      );
    }

    _inputFocusNode.unfocus();

    Future.delayed(const Duration(seconds: 10), () {
      if (mounted && _hasAnswered && _waitingForAudio) {
        setState(() {
          _waitingForAudio = false;
        });
      }
    });
  }

  void _handleSecondNext() {
    if (!_hasAnswered || _waitingForAudio) return;
    if (!_outcomeReported) {
      _outcomeReported = true;
      widget.onExerciseComplete?.call(
        widget.exercise,
        ExerciseOutcome.failed,
        failureReason: _hasRedLetters ? 'Red letters shown' : null,
      );
    }
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = _getImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma =
        exerciseConcept['native_lemma'] as Map<String, dynamic>?;

    if (imageUrl == null || imageUrl.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No image available for this concept',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
      );
    }

    if (learningLemma == null || _originalPhrase.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No phrase available for this concept',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
      );
    }

    final learningLemmaId = learningLemma['id'] as int?;
    final learningAudioPath = learningLemma['audio_path'] as String?;
    final learningTerm = learningLemma['translation'] as String?;
    final learningLanguageCode =
        (learningLemma['language_code'] as String? ?? '').toLowerCase();
    final scriptHint = _buildScriptHint(learningLemma);

    final userText = _inputController.text.trim();
    final canSubmit = userText.isNotEmpty;

    final showSubmitButton = !_hasAnswered && !_waitingForAudio && canSubmit;
    final showContinueButton = _hasAnswered && !_waitingForAudio;
    final showEvaluationOnly = _hasAnswered && _isEvaluated;
    final evalItem = PairedDictionaryItem.tryFromWorkoutConcept(exerciseConcept);
    final evalLanguages =
        evalItem == null ? const <String>[] : _languagesToShow(evalItem);
    final canRenderEvaluationCard = evalItem != null && evalLanguages.isNotEmpty;

    return Shortcuts(
      shortcuts: {
        if (showSubmitButton || showContinueButton)
          const SingleActivator(LogicalKeyboardKey.enter):
              _ClozeFreeNextButtonIntent(),
      },
      child: Actions(
        actions: {
          _ClozeFreeNextButtonIntent:
              CallbackAction<_ClozeFreeNextButtonIntent>(
            onInvoke: (_) {
              if (_hasAnswered && !_waitingForAudio) {
                _handleSecondNext();
              } else {
                _evaluateAndComplete();
              }
              return null;
            },
          ),
        },
        child: Stack(
          children: [
            GestureDetector(
              onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
              behavior: HitTestBehavior.translucent,
              child: SingleChildScrollView(
                controller: _scrollController,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!showEvaluationOnly) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(78.0, 24.0, 78.0, 12),
                        child: Center(
                          child: Container(
                            constraints: const BoxConstraints(
                                maxWidth: 300, maxHeight: 300),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12.0),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12.0),
                              child: AspectRatio(
                                aspectRatio: 1.0,
                                child: Image.network(
                                  imageUrl,
                                  fit: BoxFit.cover,
                                  cacheWidth: 600,
                                  cacheHeight: 600,
                                  filterQuality: FilterQuality.low,
                                  errorBuilder: (context, error, stackTrace) {
                                    return Container(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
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
                      ),
                      if (nativeLemma != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32.0),
                          child: Center(
                            child: Text(
                              nativeLemma['translation'] as String? ?? '',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.7),
                                  ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      if (scriptHint != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Center(
                            child: Text(
                              scriptHint,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.6),
                                  ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      const SizedBox(height: 30),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: _textFieldKey,
                              controller: _inputController,
                              focusNode: _inputFocusNode,
                              autofocus: true,
                              onTap: _ensureInputFieldVisible,
                              textCapitalization: TextCapitalization.sentences,
                              scrollPadding: const EdgeInsets.fromLTRB(
                                20,
                                20,
                                20,
                                180,
                              ),
                              onChanged: (_) => setState(() {}),
                              onSubmitted: (_) {
                                if (canSubmit) _evaluateAndComplete();
                              },
                              decoration: InputDecoration(
                                hintText: 'Type the full sentence...',
                                border: const OutlineInputBorder(),
                                filled: true,
                                fillColor: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                              ),
                              minLines: 1,
                              maxLines: null,
                              textInputAction: TextInputAction.done,
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: 24 + keyboardInset),
                    ] else ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: canRenderEvaluationCard
                            ? DictionaryItemWidget(
                                key: ValueKey<String>('cloze_free_eval_${widget.exercise.id}_${_hasRedLetters}_${_inputController.text.trim()}'),
                                item: evalItem,
                                sourceLanguageCode: widget.nativeLanguage,
                                targetLanguageCode: widget.learningLanguage,
                                languageVisibility: _languageVisibility(evalLanguages),
                                languagesToShow: evalLanguages,
                                allItems: [evalItem],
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
                                autoPlayFrontFaceAudio: false,
                                evaluationData: DictionaryItemEvaluationData(
                                  languageCode: learningLanguageCode,
                                  isSuccess: !_hasRedLetters,
                                  enteredText: _inputController.text.trim(),
                                  correctText: _originalPhrase,
                                  layout: _evaluationLayout,
                                ),
                              )
                            : Text(
                                _originalPhrase,
                                style: Theme.of(context).textTheme.bodyLarge,
                                textAlign: TextAlign.center,
                              ),
                      ),
                      if (showContinueButton) ...[
                        const SizedBox(height: 12),
                        Center(
                          child: FilledButton.icon(
                            onPressed: _handleSecondNext,
                            icon: const Icon(Icons.arrow_forward),
                            label: const Text('Next'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ],
                ),
              ),
            ),
            if (learningLemmaId != null && _hasAnswered && _waitingForAudio)
              Positioned(
                left: -1000,
                top: -1000,
                child: LemmaAudioPlayer(
                  lemmaId: learningLemmaId,
                  audioPath: learningAudioPath,
                  term: learningTerm,
                  languageCode: learningLanguageCode,
                  autoPlay: true,
                  onPlaybackComplete: () {
                    if (mounted && _hasAnswered && _waitingForAudio) {
                      setState(() {
                        _waitingForAudio = false;
                      });
                    }
                  },
                ),
              ),
            if (showSubmitButton)
              Positioned(
                right: 16,
                bottom: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: Material(
                      color: Theme.of(context)
                          .colorScheme
                          .surface
                          .withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(28),
                      elevation: 4,
                      shadowColor: Colors.black.withValues(alpha: 0.2),
                      child: InkWell(
                        onTap: () {
                          if (_hasAnswered && !_waitingForAudio) {
                            _handleSecondNext();
                          } else {
                            _evaluateAndComplete();
                          }
                        },
                        borderRadius: BorderRadius.circular(28),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Next',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.arrow_forward,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
