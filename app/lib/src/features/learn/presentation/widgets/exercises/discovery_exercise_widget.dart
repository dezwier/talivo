import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_local_concept_sync.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/concept_edit_permission.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/dictionary_card_remote_actions.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_long_press.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/report_content_drawer.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_exercise_phase_layout.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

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
  final Future<void> Function({
    required int conceptId,
    required String imageUrl,
  })? onConceptImageBackfilled;

  const DiscoveryExerciseWidget({
    super.key,
    required this.exercise,
    this.nativeLanguage,
    this.learningLanguage,
    this.autoPlay = false,
    required this.onComplete,
    this.onLemmaAudioBackfilled,
    this.onConceptImageBackfilled,
  });

  @override
  State<DiscoveryExerciseWidget> createState() =>
      _DiscoveryExerciseWidgetState();
}

class _DiscoveryExerciseWidgetState extends State<DiscoveryExerciseWidget> {
  PairedDictionaryItem? _displayItem;
  String? _kickedOffAudioForExerciseId;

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
  void initState() {
    super.initState();
    _kickoffLearningAudio();
  }

  @override
  void didUpdateWidget(covariant DiscoveryExerciseWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.exercise.id != widget.exercise.id) {
      _displayItem = null;
      _kickoffLearningAudio();
    }
  }

  /// Start audio as soon as the exercise is shown, without waiting for the
  /// dictionary card subtree to mount.
  void _kickoffLearningAudio() {
    if (_kickedOffAudioForExerciseId == widget.exercise.id) return;
    _kickedOffAudioForExerciseId = widget.exercise.id;
    final learning = widget.exercise.concept['learning_lemma'];
    if (learning is! Map<String, dynamic>) return;
    final lemmaId = learning['id'] as int?;
    if (lemmaId == null || lemmaId == 0) return;
    unawaited(
      LemmaAudioService.playLemma(
        lemmaId: lemmaId,
        audioPath: learning['audio_path'] as String?,
        term: learning['translation'] as String?,
        description: learning['description'] as String?,
        languageCode: learning['language_code'] as String?,
        useTermOverride: true,
        onAudioBackfilled: widget.onLemmaAudioBackfilled == null
            ? null
            : (url) {
                unawaited(
                  widget.onLemmaAudioBackfilled!(
                    lemmaId: lemmaId,
                    audioPath: url,
                  ),
                );
              },
      ),
    );
  }

  PairedDictionaryItem? _itemFromExercise() {
    return PairedDictionaryItem.tryFromWorkoutConcept(widget.exercise.concept);
  }

  void _backfillLessonImageIfNeeded(PairedDictionaryItem item) {
    final imageUrl = item.imageUrl?.trim();
    if (imageUrl == null || imageUrl.isEmpty) return;
    final backfill = widget.onConceptImageBackfilled;
    if (backfill == null) return;
    unawaited(
      backfill(conceptId: item.conceptId, imageUrl: imageUrl),
    );
  }

  Future<PairedDictionaryItem?> _fetchFullConceptItem(
    int conceptId, {
    required List<String> languagesToShow,
    required PairedDictionaryItem? previousItem,
  }) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    if (user == null) return null;
    try {
      final result = await DictionaryService.instance.getConceptById(
        conceptId: conceptId,
        visibleLanguageCodes: languagesToShow,
        userId: previousItem?.userId ?? user.id,
        nativeLanguageCode:
            (widget.nativeLanguage ?? user.langNative).trim().toLowerCase(),
      );
      final itemJson = result['item'] as Map<String, dynamic>?;
      if (itemJson == null) return null;
      if ((itemJson['user_id'] as int?) == null &&
          previousItem?.userId != null) {
        itemJson['user_id'] = previousItem!.userId;
      }
      final incomingTopics = itemJson['topics'] as List<dynamic>?;
      if (incomingTopics == null &&
          previousItem != null &&
          previousItem.topics.isNotEmpty) {
        itemJson['topics'] = previousItem.topics;
      }
      return PairedDictionaryItem.fromJson(itemJson);
    } catch (e, st) {
      debugPrint('Failed to load discovery concept: $e\n$st');
      return null;
    }
  }

  Future<void> _refreshDisplayItem(
    int conceptId, {
    required List<String> languagesToShow,
    required PairedDictionaryItem? previousItem,
  }) async {
    final updated = await _fetchFullConceptItem(
      conceptId,
      languagesToShow: languagesToShow,
      previousItem: previousItem,
    );
    if (updated == null || !mounted) return;
    _backfillLessonImageIfNeeded(updated);
    setState(() {
      _displayItem = updated;
    });
  }

  Future<void> _handleEdit(PairedDictionaryItem item) async {
    final languagesToShow = _languagesToShow(item);
    final editItem = await _fetchFullConceptItem(
          item.conceptId,
          languagesToShow: languagesToShow,
          previousItem: item,
        ) ??
        item;
    if (!mounted) return;
    if (editItem != _displayItem) {
      setState(() => _displayItem = editItem);
    }
    final result = await showEditConceptDrawer(
      context,
      editItem,
      onDelete: _handleDelete,
    );
    if (result?.success != true || !mounted) return;
    final savedResult = result!;
    if (mounted) {
      AppSnackbar.showSuccess(
        context,
        savedResult.closeMessage.isNotEmpty
            ? savedResult.closeMessage
            : 'Changes saved.',
        duration: const Duration(seconds: 4),
      );
    }
    if (mounted) {
      await _refreshDisplayItem(
        editItem.conceptId,
        languagesToShow: languagesToShow,
        previousItem: editItem,
      );
    }
    if (savedResult.hadLemmaMutations && mounted) {
      final processingStore =
          Provider.of<CardProcessingStore>(context, listen: false);
      processingStore.addEditInProgress(editItem.conceptId);
      runEditGenerationInBackground(
        result: savedResult,
        conceptId: editItem.conceptId,
        userId: editItem.userId,
      ).whenComplete(() {
        processingStore.removeEditInProgress(editItem.conceptId);
        if (mounted) {
          _refreshDisplayItem(
            editItem.conceptId,
            languagesToShow: languagesToShow,
            previousItem: editItem,
          );
        }
      });
    }
  }

  Future<void> _handleDelete(PairedDictionaryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );
    if (confirmed != true || !mounted) return;
    final processingStore =
        Provider.of<CardProcessingStore>(context, listen: false);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    try {
      final conceptId = item.conceptId;
      await DictionaryService.instance.deleteConcept(conceptId: conceptId);
      await DictionaryLocalConceptSync.onConceptDeleted(
        conceptId: conceptId,
        userId: auth.currentUser?.id,
        processingStore: processingStore,
      );
      if (!mounted) return;
      final navigator = Navigator.of(context);
      await navigator.maybePop();
      await navigator.maybePop();
      if (!mounted) return;
      AppSnackbar.showSuccess(
        context,
        l10n.topicsTranslationDeletedSuccess,
      );
    } catch (e) {
      if (mounted) {
        AppSnackbar.showError(context, 'Failed to delete translation');
      }
    }
  }

  Future<void> _handleGenerateMissingLemma(
    int conceptId,
    String languageCode,
  ) async {
    await generateMissingLemmaForLanguage(
      context,
      conceptId: conceptId,
      languageCode: languageCode,
      refreshConcept: (id) => _refreshDisplayItem(
        id,
        languagesToShow: _languagesToShow(
          _displayItem ?? _itemFromExercise()!,
        ),
        previousItem: _displayItem ?? _itemFromExercise(),
      ),
    );
  }

  Future<String?> _learnBlockedMessage(PairedDictionaryItem item) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final learningCode = (widget.learningLanguage ?? user?.langLearning ?? '')
        .trim()
        .toLowerCase();
    if (user == null || learningCode.isEmpty) return null;
    return learnBlockedMessageForNewCard(
      context: context,
      user: user,
      learningLanguageCode: learningCode,
      conceptId: item.conceptId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = _displayItem ?? _itemFromExercise();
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

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = auth.currentUser;
    final l10n = AppLocalizations.of(context)!;
    final topics = Provider.of<TopicsProvider>(context, listen: false).topics;
    final uid = currentUser?.id;
    final showLongPress = uid != null && item.conceptId != 0;
    final learningCode =
        (widget.learningLanguage ?? currentUser?.langLearning)?.trim();
    final editEnabled = showLongPress &&
        userCanEditConcept(
          item,
          uid,
          topics,
          isAdmin: currentUser?.isAdmin == true,
        );
    final learnAvail = learnCardAvailability(
      item: item,
      currentUserId: uid,
      learningLanguageCode: learningCode,
    );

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

    return ClozeExercisePhaseLayout(
      showEvaluationOnly: false,
      cardHorizontalPadding: 0,
      card: DictionaryItemWidget(
        key: ValueKey<String>(
          'discovery_${widget.exercise.id}_${item.conceptId}',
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
        showLongPressActions: showLongPress,
        showActionButtons: false,
        editEnabled: editEnabled,
        editDisabledMessage:
            editEnabled ? '' : l10n.dictionaryLongPressEditDisabled,
        onEditPressed: () => _handleEdit(item),
        learnEnabled: showLongPress,
        learnDisabledMessage: learnCardDisabledMessage(l10n, learnAvail),
        onLearnPressed: () => SingleConceptLessonNotifier().request(
          item.conceptId,
          context: context,
        ),
        onLearnBlockedMessage: () => _learnBlockedMessage(item),
        reportEnabled: showLongPress,
        reportDisabledMessage: l10n.dictionaryLongPressReportDisabled,
        onReportPressed: () => showReportContentDrawer(context, item: item),
        onItemUpdated: (updatedItem) {
          _backfillLessonImageIfNeeded(updatedItem);
          unawaited(
            _refreshDisplayItem(
              updatedItem.conceptId,
              languagesToShow: languagesToShow,
              previousItem: updatedItem,
            ),
          );
        },
        onGenerateMissingLemma:
            showLongPress ? _handleGenerateMissingLemma : null,
        currentUserId: uid,
        onRefreshConcept: showLongPress
            ? (conceptId) => _refreshDisplayItem(
                  conceptId,
                  languagesToShow: languagesToShow,
                  previousItem: item,
                )
            : null,
        autoPlayImmersionFaceAudio: true,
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
        cardOuterPaddingOverride: kLessonDictionaryCardOuterPadding,
      ),
    );
  }
}
