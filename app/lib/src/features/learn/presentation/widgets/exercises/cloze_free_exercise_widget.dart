import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_performance.dart';
import 'package:archipelago/src/features/learn/utils/cloze_evaluation.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/exercise_evaluation_helpers.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:provider/provider.dart';

/// Intent for Next button action
class _ClozeFreeNextButtonIntent extends Intent {
  const _ClozeFreeNextButtonIntent();
}

class _ClozeFreeSkipButtonIntent extends Intent {
  const _ClozeFreeSkipButtonIntent();
}

class _ClozeFreeHintButtonIntent extends Intent {
  const _ClozeFreeHintButtonIntent();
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
  final Future<void> Function({
    required int lemmaId,
    required String audioPath,
  })? onLemmaAudioBackfilled;

  const ClozeFreeExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onExerciseStart,
    this.onExerciseComplete,
    this.onLemmaAudioBackfilled,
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
  /// Updates without [setState] when autoplay finishes so the evaluation card is not rebuilt.
  final ValueNotifier<bool> _waitingForAudio = ValueNotifier<bool>(false);
  bool _isEvaluated = false;
  bool _hasRedLetters = false;
  bool _hasStartedTracking = false;
  bool _outcomeReported = false;
  int _hintCount = 0;
  bool _hintUsed = false;
  bool _wasSkipped = false;
  bool _markAsCorrectOverride = false;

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
    _waitingForAudio.dispose();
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
        _waitingForAudio.value = false;
        _hasStartedTracking = false;
        _isEvaluated = false;
        _hasRedLetters = false;
        _outcomeReported = false;
        _hintCount = 0;
        _hintUsed = false;
        _wasSkipped = false;
        _markAsCorrectOverride = false;
      });
    } else {
      _hasAnswered = false;
      _waitingForAudio.value = false;
      _hasStartedTracking = false;
      _isEvaluated = false;
      _hasRedLetters = false;
      _outcomeReported = false;
      _hintCount = 0;
      _hintUsed = false;
      _wasSkipped = false;
      _markAsCorrectOverride = false;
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

  List<String> _languagesToShow(PairedDictionaryItem item) {
    return exerciseLanguagesToShow(
      item,
      nativeLanguage: widget.nativeLanguage,
      learningLanguage: widget.learningLanguage,
    );
  }

  Map<String, bool> _languageVisibility(List<String> codes) {
    return exerciseLanguageVisibility(codes);
  }

  bool get _isFailureAttempt => _hasRedLetters || _hintUsed || _wasSkipped;
  bool get _isEffectiveFailureAttempt =>
      _isFailureAttempt && !_markAsCorrectOverride;

  ExerciseOutcome _resolveOutcome() {
    if (_isEffectiveFailureAttempt) return ExerciseOutcome.failed;
    return ExerciseOutcome.succeeded;
  }

  String? _failureReason() {
    if (_wasSkipped) return 'Skipped';
    if (_hintUsed) return 'Hint used';
    if (_hasRedLetters) return 'Red letters shown';
    return null;
  }

  bool _computeHasRedLetters(String userText) {
    final expectedText = _originalPhrase.trim();
    final normalizedUser = normalizeClozeText(userText);
    final normalizedExpected = normalizeClozeText(expectedText);
    return normalizedUser != normalizedExpected;
  }

  void _handleHint() {
    if (_hasAnswered || _waitingForAudio.value) return;

    final expectedChars = _originalPhrase.characters.toList();
    final inputChars = _inputController.text.characters.toList();
    final compareLength = expectedChars.length > inputChars.length
        ? expectedChars.length
        : inputChars.length;
    int? fixIndex;
    String replacement = '';
    for (int i = 0; i < compareLength; i++) {
      final expected = i < expectedChars.length ? expectedChars[i] : '';
      final actual = i < inputChars.length ? inputChars[i] : '';
      if (normalizeClozeText(actual) != normalizeClozeText(expected)) {
        fixIndex = i;
        replacement = expected;
        break;
      }
    }

    if (fixIndex == null) return;

    final updatedChars = List<String>.from(inputChars);
    if (fixIndex < updatedChars.length) {
      updatedChars[fixIndex] = replacement;
    } else if (replacement.isNotEmpty) {
      updatedChars.add(replacement);
    }

    final corrected = updatedChars.join();
    setState(() {
      _hintUsed = true;
      _hintCount++;
      _isEvaluated = false;
      _inputController.text = corrected;
      _inputController.selection =
          TextSelection.collapsed(offset: corrected.length);
    });
    _inputFocusNode.requestFocus();
  }

  void _handleSkip() {
    if (_hasAnswered || _waitingForAudio.value) return;
    if (!_isEvaluated) {
      _evaluateAndComplete(forceFailure: true);
      return;
    }
    setState(() {
      _wasSkipped = true;
      _hasRedLetters = true;
    });
    _handleComplete();
  }

  void _evaluateAndComplete({bool forceFailure = false}) {
    if (_isEvaluated || _hasAnswered || _waitingForAudio.value) return;

    final userText = _inputController.text.trim();
    final hasRedLetters = forceFailure ? true : _computeHasRedLetters(userText);

    setState(() {
      _isEvaluated = true;
      _hasRedLetters = hasRedLetters;
      if (forceFailure) {
        _wasSkipped = true;
      }
    });

    _handleComplete();
  }

  void _handleComplete() {
    if (_hasAnswered || _waitingForAudio.value) return;

    setState(() {
      _hasAnswered = true;
      _waitingForAudio.value = true;
    });

    final resolvedOutcome = _resolveOutcome();
    if (resolvedOutcome == ExerciseOutcome.succeeded) {
      _outcomeReported = true;
      widget.onExerciseComplete?.call(
        widget.exercise,
        resolvedOutcome,
        hintCount: _hintCount,
      );
    }

    _inputFocusNode.unfocus();

    Future.delayed(const Duration(seconds: 5), () {
      if (mounted && _hasAnswered && _waitingForAudio.value) {
        _waitingForAudio.value = false;
      }
    });
  }

  void _handleSecondNext() {
    if (!_hasAnswered || _waitingForAudio.value) return;
    if (!_outcomeReported) {
      _outcomeReported = true;
      widget.onExerciseComplete?.call(
        widget.exercise,
        _resolveOutcome(),
        hintCount: _hintCount,
        failureReason: _failureReason(),
      );
    }
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    const contentHorizontalPadding = 32.0;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    const nextButtonHeight = 48.0;
    const nextButtonMargin = 16.0;
    final safeBottomInset = MediaQuery.paddingOf(context).bottom;
    final bottomNextButtonSlotHeight =
        nextButtonHeight + (nextButtonMargin * 2) + safeBottomInset;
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
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final languagesWithGender = languages
        .where((lg) => lg.hasGender)
        .map((lg) => lg.code.toLowerCase())
        .toSet();
    final languagesWithMultipleArticles = languages
        .where((lg) => lg.hasMultipleArticles)
        .map((lg) => lg.code.toLowerCase())
        .toSet();
    final scriptHint = _buildScriptHint(learningLemma);
    final scriptLabel =
        scriptHint?.replaceFirst(RegExp(r'^Script:\s*', caseSensitive: false), '');
    final nativeTranslation =
        (nativeLemma?['translation'] as String? ?? '').trim();
    final translationWithScript = nativeTranslation.isEmpty
        ? (scriptLabel == null || scriptLabel.isEmpty
            ? ''
            : '($scriptLabel)')
        : (scriptLabel == null || scriptLabel.isEmpty
            ? nativeTranslation
            : '$nativeTranslation ($scriptLabel)');
    final translationLineMeta = nativeTranslation.isNotEmpty
        ? scriptMetaFromLemmaJson(nativeLemma)
        : scriptMetaFromLemmaJson(learningLemma);
    final translationLineEv = nativeTranslation.isNotEmpty
        ? (nativeLemma?['language_code'] as String? ?? '').toLowerCase() ==
            'ev'
        : learningLanguageCode == 'ev';
    final translationDisplay = translationLineEv
        ? transcribeToTengwar(translationWithScript)
        : translationWithScript;
    final learningScriptMeta = scriptMetaFromLemmaJson(learningLemma);
    final learningEvForTyping = learningLanguageCode == 'ev';
    final applyExerciseSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: entryKindFromLemmaJson(learningLemma),
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.learningLanguage,
      sessionNativeLanguageCode: widget.nativeLanguage,
    );
    final clozePhraseRichBaseStyle =
        (Theme.of(context).textTheme.bodyLarge ?? const TextStyle(fontSize: 16))
            .copyWith(
      fontFamily: learningEvForTyping ? 'TengwarAnnatar' : null,
    );
    final clozeTypingStyle = scriptScaledLemmaTextStyle(
      clozePhraseRichBaseStyle,
      scriptName: learningScriptMeta.scriptName,
      scriptCode: learningScriptMeta.scriptCode,
      learningFontSizeFromApi: learningScriptMeta.learningFontSize,
      disableScaling: learningEvForTyping,
      applyDbScriptSizing: applyExerciseSizing,
      learningFontSizingContext: learningFontSizingContext,
    );
    final applyTranslationScriptSizing =
        applyExerciseSizing && nativeTranslation.isEmpty;
    final evalItem = PairedDictionaryItem.tryFromWorkoutConcept(exerciseConcept);
    final entryKind = evalItem
        ?.getCardByLanguage(learningLanguageCode)
        ?.entryKind
        ?.trim()
        .toLowerCase();
    final evaluationLayout = exerciseEvaluationLayoutForEntryKind(entryKind);
    final entryKindForHint = entryKind ??
        entryKindFromLemmaJson(learningLemma)?.trim().toLowerCase();
    final l10n = AppLocalizations.of(context)!;
    final hintLangCode = learningLanguageCode.isNotEmpty
        ? learningLanguageCode
        : (widget.learningLanguage ?? '').toLowerCase();
    Language? hintLanguageMeta;
    for (final lg in languages) {
      if (lg.code.toLowerCase() == hintLangCode) {
        hintLanguageMeta = lg;
        break;
      }
    }
    final resolvedHintLanguageName = hintLanguageMeta != null
        ? getLanguageDisplayName(context, hintLanguageMeta)
        : (hintLangCode.isNotEmpty ? hintLangCode.toUpperCase() : '?');
    final inputHintText = entryKindForHint == 'word'
        ? l10n.learnClozeFreeInputHintWord(resolvedHintLanguageName)
        : l10n.learnClozeFreeInputHintFullSentence(resolvedHintLanguageName);

    final userText = _inputController.text.trim();
    final canSubmit = userText.isNotEmpty || _hintUsed;
    final showEnterButton =
        !_hasAnswered && !_waitingForAudio.value && canSubmit;
    final showActionButtons = !_hasAnswered && !_waitingForAudio.value;
    final showEvaluationOnly = _hasAnswered && _isEvaluated;
    final evalLanguages =
        evalItem == null ? const <String>[] : _languagesToShow(evalItem);
    final canRenderEvaluationCard = evalItem != null && evalLanguages.isNotEmpty;
    final evaluationCardKey =
        ValueKey<String>('cloze_free_eval_${widget.exercise.id}');

    DictionaryItemWidget buildEvaluationCard() {
      return DictionaryItemWidget(
        key: evaluationCardKey,
        item: evalItem!,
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
        autoPlayImmersionFaceAudio: false,
        useHubScrollableFaces: true,
        flashcardFacePair: DictionaryFlashcardFacePair.learning,
        languagesWithGender: languagesWithGender,
        languagesWithMultipleArticles: languagesWithMultipleArticles,
        evaluationData: DictionaryItemEvaluationData(
          languageCode: learningLanguageCode,
          isSuccess: !_isFailureAttempt,
          isNeutral: _wasSkipped || _hintUsed,
          enteredText: _inputController.text.trim(),
          correctText: _originalPhrase,
          layout: evaluationLayout,
          scriptHint: scriptHint,
        ),
      );
    }

    return ValueListenableBuilder<bool>(
      valueListenable: _waitingForAudio,
      builder: (context, waitingAudio, scrollChild) {
        final showContinueButton = _hasAnswered && !waitingAudio;
        final showEnterShortcut =
            !_hasAnswered && !waitingAudio && canSubmit;
        final showEscapeShortcuts = !_hasAnswered && !waitingAudio;

        return Shortcuts(
          shortcuts: {
            if (showEnterShortcut || showContinueButton)
              const SingleActivator(LogicalKeyboardKey.enter):
                  _ClozeFreeNextButtonIntent(),
            if (showEscapeShortcuts)
              const SingleActivator(LogicalKeyboardKey.escape):
                  _ClozeFreeSkipButtonIntent(),
          },
          child: Actions(
            actions: {
              _ClozeFreeNextButtonIntent:
                  CallbackAction<_ClozeFreeNextButtonIntent>(
                onInvoke: (_) {
                  if (_hasAnswered && !waitingAudio) {
                    _handleSecondNext();
                  } else {
                    _evaluateAndComplete();
                  }
                  return null;
                },
              ),
              _ClozeFreeSkipButtonIntent:
                  CallbackAction<_ClozeFreeSkipButtonIntent>(
                onInvoke: (_) {
                  _handleSkip();
                  return null;
                },
              ),
              _ClozeFreeHintButtonIntent:
                  CallbackAction<_ClozeFreeHintButtonIntent>(
                onInvoke: (_) {
                  _handleHint();
                  return null;
                },
              ),
            },
            child: Stack(
              children: [
                scrollChild!,
                if (showEvaluationOnly)
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 16,
                    child: SafeArea(
                      top: false,
                      child: SizedBox(
                        height: nextButtonHeight,
                        child: Opacity(
                          opacity: showContinueButton ? 1 : 0,
                          child: IgnorePointer(
                            ignoring: !showContinueButton,
                            child: ExerciseNextButton(
                              onPressed: _handleSecondNext,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (learningLemmaId != null &&
                    _hasAnswered &&
                    waitingAudio)
                  Positioned(
                    left: -1000,
                    top: -1000,
                    child: LemmaAudioPlayer(
                      lemmaId: learningLemmaId,
                      audioPath: learningAudioPath,
                      term: learningTerm,
                      languageCode: learningLanguageCode,
                      useTermOverrideWhenGenerating: true,
                      autoPlay: true,
                      onAudioUrlUpdated: widget.onLemmaAudioBackfilled == null
                          ? null
                          : (String url) {
                              unawaited(
                                widget.onLemmaAudioBackfilled!(
                                  lemmaId: learningLemmaId,
                                  audioPath: url,
                                ),
                              );
                            },
                      onPlaybackComplete: () {
                        if (mounted &&
                            _hasAnswered &&
                            _waitingForAudio.value) {
                          _waitingForAudio.value = false;
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
      child: GestureDetector(
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        behavior: HitTestBehavior.translucent,
        child: SingleChildScrollView(
          controller: _scrollController,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
                    // Prewarm card face measurement before evaluation is shown, so the
                    // visible transition doesn't jump when back/front heights differ.
                    if (canRenderEvaluationCard && !showEvaluationOnly)
                      Offstage(
                        offstage: true,
                        child: buildEvaluationCard(),
                      ),
                    if (!showEvaluationOnly) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(78.0, 16.0, 78.0, 12),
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
                                  cacheWidth: 1024,
                                  cacheHeight: 1024,
                                  filterQuality: FilterQuality.medium,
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
                      const SizedBox(height: 4),
                      if (translationWithScript.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: contentHorizontalPadding,
                          ),
                          child: Center(
                            child: Text.rich(
                              TextSpan(
                                children: textSpansForSingleScriptPhrase(
                                  translationDisplay,
                                  Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withValues(alpha: 0.7),
                                          ) ??
                                      TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.7),
                                      ),
                                  scriptName: translationLineMeta.scriptName,
                                  scriptCode: translationLineMeta.scriptCode,
                                  learningFontSizeFromApi:
                                      translationLineMeta.learningFontSize,
                                  useTengwarFont: translationLineEv,
                                  applyDbScriptSizing: applyTranslationScriptSizing,
                                  learningFontSizingContext:
                                      learningFontSizingContext,
                                ),
                              ),
                              textHeightBehavior:
                                  kScriptAwareRichTextHeightBehavior,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: contentHorizontalPadding,
                        ),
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
                              style: clozeTypingStyle,
                              scrollPadding: const EdgeInsets.fromLTRB(
                                20,
                                20,
                                20,
                                180,
                              ),
                              onChanged: (_) => setState(() {}),
                              onSubmitted: (_) {
                                if (showEnterButton) _evaluateAndComplete();
                              },
                              decoration: InputDecoration(
                                hintText: inputHintText,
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
                      SizedBox(height: 16 + keyboardInset),
                      if (showActionButtons)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 60.0),
                          child: Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _handleSkip,
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                    minimumSize: const Size(0, 38),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  icon: const Icon(Icons.flag_outlined),
                                  label: const Text('Skip'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _handleHint,
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                    minimumSize: const Size(0, 38),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  icon: const Icon(Icons.lightbulb_outline),
                                  label: const Text('Hint'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: showEnterButton
                                      ? _evaluateAndComplete
                                      : null,
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 10,
                                    ),
                                    minimumSize: const Size(0, 38),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                  ),
                                  icon: const Icon(Icons.keyboard_return),
                                  label: const Text('Enter'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 16),
                    ] else ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: canRenderEvaluationCard
                            ? buildEvaluationCard()
                            : Text.rich(
                                TextSpan(
                                  children: textSpansForSingleScriptPhrase(
                                    learningEvForTyping
                                        ? transcribeToTengwar(_originalPhrase)
                                        : _originalPhrase,
                                    clozePhraseRichBaseStyle,
                                    scriptName: learningScriptMeta.scriptName,
                                    scriptCode: learningScriptMeta.scriptCode,
                                    learningFontSizeFromApi:
                                        learningScriptMeta.learningFontSize,
                                    useTengwarFont: learningEvForTyping,
                                    applyDbScriptSizing: applyExerciseSizing,
                                    learningFontSizingContext:
                                        learningFontSizingContext,
                                  ),
                                ),
                                textAlign: TextAlign.center,
                                textHeightBehavior:
                                    kScriptAwareRichTextHeightBehavior,
                              ),
                      ),
                      if (_hasRedLetters)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('Mark as correct'),
                                Checkbox(
                                  value: _markAsCorrectOverride,
                                  visualDensity: VisualDensity.compact,
                                  onChanged: (value) {
                                    setState(() {
                                      _markAsCorrectOverride = value ?? false;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      SizedBox(
                        height: showEvaluationOnly
                            ? bottomNextButtonSlotHeight
                            : 24,
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
