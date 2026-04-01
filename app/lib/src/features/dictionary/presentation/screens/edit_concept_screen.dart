import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/features/create/data/lemma_service.dart';
import 'package:archipelago/src/features/shared/data/notifications_service.dart';
import 'package:archipelago/src/utils/exif_utils.dart';

/// Result of saving the edit dialog. [phraseChanged] is true when the concept term was changed.
class ManualLemmaUpdate {
  final String languageCode;
  final String phrase;
  final int? cardId;

  const ManualLemmaUpdate({
    required this.languageCode,
    required this.phrase,
    required this.cardId,
  });
}

class EditResult {
  final bool success;
  final bool phraseChanged;
  final bool hadLemmaMutations;
  final bool imageUpdated;
  final List<String> autoGenerateLanguages;
  final List<ManualLemmaUpdate> manualLemmaUpdates;
  final String updatedTerm;
  final String? updatedDescription;
  final String? updatedAttribution;
  final String closeMessage;

  const EditResult({
    required this.success,
    required this.phraseChanged,
    required this.hadLemmaMutations,
    this.imageUpdated = false,
    this.autoGenerateLanguages = const [],
    this.manualLemmaUpdates = const [],
    this.updatedTerm = '',
    this.updatedDescription,
    this.updatedAttribution,
    this.closeMessage = '',
  });
}

Future<void> runEditGenerationInBackground({
  required EditResult result,
  required int conceptId,
  required int? userId,
}) async {
  if (!result.hadLemmaMutations) return;
  try {
    for (final languageCode in result.autoGenerateLanguages) {
      final generateResult = await LemmaService.generateLemma(
        term: result.updatedTerm,
        targetLanguage: languageCode,
        description: result.updatedDescription,
        attribution: result.updatedAttribution,
        conceptId: conceptId,
      );
      if (generateResult['success'] != true) continue;
      final generationData = generateResult['data'] as Map<String, dynamic>?;
      final lemmaId = await _resolveBackgroundLemmaId(
        conceptId: conceptId,
        userId: userId,
        languageCode: languageCode,
        fallbackCardId: null,
        generationData: generationData,
      );
      if (lemmaId == null) continue;
      await GrammarBreakdownService.invalidateForLemma(lemmaId: lemmaId);
      final lemmaTerm = await _resolveBackgroundLemmaTranslation(
        conceptId: conceptId,
        userId: userId,
        languageCode: languageCode,
        lemmaId: lemmaId,
        generationData: generationData,
      );
      await LemmaAudioService.generateAudio(
        lemmaId: lemmaId,
        term: lemmaTerm,
        languageCode: languageCode,
      );
    }

    for (final manual in result.manualLemmaUpdates) {
      int lemmaId = manual.cardId ?? 0;
      String? generatedDescription;
      String? generatedIpa;

      if (lemmaId == 0) {
        final created = await DictionaryService.instance.createCard(
          conceptId: conceptId,
          languageCode: manual.languageCode,
          translation: manual.phrase,
        );
        lemmaId = (created['id'] as int?) ?? 0;
      } else {
        await DictionaryService.instance.updateCard(
          cardId: lemmaId,
          translation: manual.phrase,
        );
      }

      if (lemmaId == 0) {
        final resolved = await _resolveBackgroundLemmaId(
          conceptId: conceptId,
          userId: userId,
          languageCode: manual.languageCode,
          fallbackCardId: null,
        );
        if (resolved != null) lemmaId = resolved;
      }
      if (lemmaId == 0) continue;
      await GrammarBreakdownService.invalidateForLemma(lemmaId: lemmaId);

      final ipaResult = await LemmaService.generateIpaFromPhrase(
        phrase: manual.phrase,
        targetLanguage: manual.languageCode,
      );
      if (ipaResult['success'] == true) {
        generatedIpa =
            (ipaResult['data'] as Map<String, dynamic>?)?['ipa'] as String?;
      }

      final descriptionResult =
          await LemmaService.generateDescriptionFromPhrase(
        phrase: manual.phrase,
        targetLanguage: manual.languageCode,
      );
      if (descriptionResult['success'] == true) {
        generatedDescription = (descriptionResult['data']
            as Map<String, dynamic>?)?['description'] as String?;
      }

      if ((generatedIpa != null && generatedIpa.isNotEmpty) ||
          (generatedDescription != null && generatedDescription.isNotEmpty)) {
        await DictionaryService.instance.updateCard(
          cardId: lemmaId,
          ipa: generatedIpa,
          description: generatedDescription,
        );
      }

      await LemmaAudioService.generateAudio(
        lemmaId: lemmaId,
        term: manual.phrase,
        description: generatedDescription,
        languageCode: manual.languageCode,
      );
    }
  } finally {
    await NotificationsService.ensureCardEdit(conceptId);
  }
}

Future<int?> _resolveBackgroundLemmaId({
  required int conceptId,
  required int? userId,
  required String languageCode,
  required int? fallbackCardId,
  Map<String, dynamic>? generationData,
}) async {
  final generatedId =
      generationData?['id'] as int? ?? generationData?['lemma_id'] as int?;
  if (generatedId != null && generatedId > 0) return generatedId;
  if (fallbackCardId != null && fallbackCardId > 0) return fallbackCardId;
  final lemmas = await DictionaryService.instance.getLemmasOnly(
    conceptId,
    [languageCode.toLowerCase()],
    userId: userId,
    nativeLanguageCode: null,
  );
  if (lemmas.isEmpty) return null;
  return (lemmas.first as Map<String, dynamic>)['id'] as int?;
}

Future<String?> _resolveBackgroundLemmaTranslation({
  required int conceptId,
  required int? userId,
  required String languageCode,
  required int lemmaId,
  Map<String, dynamic>? generationData,
}) async {
  final generatedTranslation = generationData?['translation'] as String?;
  if (generatedTranslation != null && generatedTranslation.trim().isNotEmpty) {
    return generatedTranslation.trim();
  }
  final lemmas = await DictionaryService.instance.getLemmasOnly(
    conceptId,
    [languageCode.toLowerCase()],
    userId: userId,
    nativeLanguageCode: null,
  );
  if (lemmas.isEmpty) return null;
  Map<String, dynamic>? matched;
  for (final lemma in lemmas) {
    final map = lemma as Map<String, dynamic>;
    if (map['id'] == lemmaId) {
      matched = map;
      break;
    }
  }
  final resolved = (matched ?? lemmas.first as Map<String, dynamic>)['translation'] as String?;
  if (resolved == null || resolved.trim().isEmpty) return null;
  return resolved.trim();
}

class EditConceptScreen extends StatefulWidget {
  final PairedDictionaryItem item;
  final ScrollController? scrollController;
  final Future<void> Function(PairedDictionaryItem item)? onDelete;

  const EditConceptScreen({
    super.key,
    required this.item,
    this.scrollController,
    this.onDelete,
  });

  @override
  State<EditConceptScreen> createState() => _EditConceptScreenState();
}

class _EditConceptScreenState extends State<EditConceptScreen> {
  late EditConceptController _controller;
  final ImagePicker _imagePicker = ImagePicker();

  int? _remainingToday;
  int? _dailyLimit;
  bool _quotaLoading = false;
  bool _quotaLoadedForPhraseChange = false;
  bool _isGeneratingImage = false;
  bool _isPickingImage = false;
  bool _isApplyingChanges = false;
  bool _isAdvancedExpanded = false;

  @override
  void initState() {
    super.initState();
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    _controller = EditConceptController(
      item: widget.item,
      topicsProvider: topicsProvider,
      authProvider: authProvider,
    );
    _controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {
        if (!_phraseChanged) {
          _quotaLoadedForPhraseChange = false;
          _remainingToday = null;
          _dailyLimit = null;
        }
      });
    }
  }

  bool get _phraseChanged {
    final original = (widget.item.conceptTerm ?? '').trim();
    final current = _controller.termController.text.trim();
    return current != original;
  }

  bool get _hasAutogenerateEnabled {
    return _controller.languageLemmaStates.any((s) => s.autogenerate);
  }

  bool get _isBusy {
    return _controller.isLoading ||
        _isApplyingChanges ||
        _isGeneratingImage ||
        _isPickingImage;
  }

  Future<void> _loadQuotaForPhraseChange() async {
    if (_quotaLoading || _quotaLoadedForPhraseChange || !mounted) return;
    setState(() => _quotaLoading = true);
    final result = await ConceptService.getDailyQuota();
    if (!mounted) return;
    setState(() {
      _quotaLoading = false;
      _quotaLoadedForPhraseChange = true;
      if (result['success'] == true && result['data'] != null) {
        final data = result['data'] as Map<String, dynamic>;
        _remainingToday =
            data['remaining_today'] as int? ?? data['remainingToday'] as int?;
        _dailyLimit = data['limit'] as int? ?? data['dailyLimit'] as int?;
      }
    });
  }

  static const double _topicButtonSize = 30;
  static const double _topicButtonGap = 8;

  Widget _buildTopicButtons(BuildContext context) {
    if (_controller.isLoadingTopics) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
            ),
          ),
        ),
      );
    }

    final topics = _controller.topics;
    return Wrap(
      spacing: _topicButtonGap,
      runSpacing: _topicButtonGap,
      children: [
        for (final topic in topics) _buildTopicButton(context, topic),
      ],
    );
  }

  Future<void> _pickPhotoDateTime() async {
    final initial = _controller.photoCreatedAt ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted) return;
    _controller.setPhotoCreatedAt(DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? 0,
      time?.minute ?? 0,
    ));
  }

  Widget _buildPhotoDateTimeField(BuildContext context) {
    final photoCreatedAt = _controller.photoCreatedAt;
    final formatter = DateFormat.yMd().add_Hm();
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _controller.isLoading ? null : _pickPhotoDateTime,
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(
              photoCreatedAt != null
                  ? formatter.format(photoCreatedAt)
                  : AppLocalizations.of(context)!.createSetPhotoDateAndTime,
            ),
          ),
        ),
        if (photoCreatedAt != null) ...[
          const SizedBox(width: 8),
          IconButton(
            onPressed:
                _controller.isLoading ? null : _controller.clearPhotoCreatedAt,
            icon: const Icon(Icons.clear),
            tooltip: AppLocalizations.of(context)!.commonClearTooltip,
          ),
        ],
      ],
    );
  }

  Widget _buildTopicButton(BuildContext context, Topic topic) {
    final isSelected = _controller.selectedTopics.any((t) => t.id == topic.id);

    return SizedBox(
      width: _topicButtonSize,
      height: _topicButtonSize,
      child: OutlinedButton(
        onPressed: () {
          _controller.toggleTopic(topic);
        },
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(_topicButtonSize, _topicButtonSize),
          side: BorderSide(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
          backgroundColor: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: Text(
          topic.icon != null && topic.icon!.isNotEmpty ? topic.icon! : '📁',
          style:
              TextStyle(fontSize: AppTypography.scaleFontSize(20), height: 1.0),
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    final originalTerm = (widget.item.conceptTerm ?? '').trim();
    final newTerm = _controller.termController.text.trim();
    final phraseChanged = newTerm != originalTerm;
    setState(() => _isApplyingChanges = true);
    final autoGenerateLanguages = <String>[];
    final manualLemmaUpdates = <ManualLemmaUpdate>[];
    final success = await _controller.updateConcept();
    if (!success) {
      if (mounted) {
        setState(() => _isApplyingChanges = false);
      }
      return;
    }
    try {
      if (_controller.pendingImageSelection != null) {
        final pending = _controller.pendingImageSelection!;
        final imageResult = await FlashcardService.uploadConceptImage(
          conceptId: widget.item.conceptId,
          bytes: pending.bytes,
          filename: pending.filename,
        );
        if (imageResult['success'] != true) {
          final message = imageResult['message'] as String? ??
              AppLocalizations.of(context)!.createImageUploadFailed;
          throw Exception(message);
        }
      }

      for (final state in _controller.languageLemmaStates) {
        if (phraseChanged && state.autogenerate) {
          autoGenerateLanguages.add(state.languageCode);
          continue;
        }
        if (!state.autogenerate && state.phraseChanged) {
          final phrase = state.phraseController.text.trim();
          if (phrase.isNotEmpty) {
            manualLemmaUpdates.add(
              ManualLemmaUpdate(
                languageCode: state.languageCode,
                phrase: phrase,
                cardId: state.cardId,
              ),
            );
          }
        }
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
      setState(() => _isApplyingChanges = false);
      return;
    }

    if (!mounted) return;

    setState(() => _isApplyingChanges = false);
    if (success) {
      final hadLemmaMutations =
          autoGenerateLanguages.isNotEmpty || manualLemmaUpdates.isNotEmpty;
      final imageUpdated = _controller.pendingImageSelection != null;
      final updatedDescription =
          _controller.descriptionController.text.trim().isEmpty
              ? null
              : _controller.descriptionController.text.trim();
      final updatedAttribution =
          _controller.attributionController.text.trim().isEmpty
              ? null
              : _controller.attributionController.text.trim();
      Navigator.of(context).pop(
        EditResult(
          success: true,
          phraseChanged: phraseChanged,
          hadLemmaMutations: hadLemmaMutations,
          imageUpdated: imageUpdated,
          autoGenerateLanguages: autoGenerateLanguages,
          manualLemmaUpdates: manualLemmaUpdates,
          updatedTerm: newTerm,
          updatedDescription: updatedDescription,
          updatedAttribution: updatedAttribution,
          closeMessage: _buildCloseMessage(
            imageUpdated: imageUpdated,
            autoGenerateLanguages: autoGenerateLanguages,
            manualLemmaUpdates: manualLemmaUpdates,
          ),
        ),
      );
    }
  }

  Future<void> _handleDeleteCard() async {
    if (_isBusy) return;
    // If a parent delete handler is provided, delegate completely so we don't
    // show two stacked confirmation dialogs.
    if (widget.onDelete != null) {
      await widget.onDelete!(widget.item);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteDictionaryDialog(),
    );
    if (confirmed != true || !mounted) return;

    try {
      await DictionaryService.instance.deleteConcept(
        conceptId: widget.item.conceptId,
      );
      if (!mounted) return;
      final navigator = Navigator.of(context);
      // When opened from concept drawer, close edit + concept drawers.
      await navigator.maybePop();
      await navigator.maybePop();
      AppSnackbar.showSuccess(
        context,
        AppLocalizations.of(context)!.createConceptDeletedSuccessfully,
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        AppLocalizations.of(context)!.createFailedToDeleteConcept(e.toString()),
      );
    }
  }

  Future<void> _generateImageFromCaption() async {
    if (_isBusy) return;
    final caption = _controller.termController.text.trim();
    if (caption.isEmpty) {
      AppSnackbar.showError(
          context, AppLocalizations.of(context)!.createCaptionRequired);
      return;
    }
    setState(() => _isGeneratingImage = true);
    try {
      final generated = await FlashcardService.generateImagePreview(
        term: caption,
        description: _controller.descriptionController.text.trim().isEmpty
            ? null
            : _controller.descriptionController.text.trim(),
        topicDescription: null,
      );
      if (!mounted) return;
      if (generated['success'] != true) {
        final message = generated['message'] as String? ??
            AppLocalizations.of(context)!.createImageUploadFailed;
        AppSnackbar.showError(context, message);
        return;
      }
      final dynamic generatedFile = generated['data'];
      final bytes = Uint8List.fromList(
        List<int>.from(await generatedFile.readAsBytes() as List),
      );
      var filename = 'generated_image.jpg';
      final dynamic path = generatedFile.path;
      if (path is String && path.isNotEmpty) {
        final segments = path.split('/');
        if (segments.isNotEmpty && segments.last.isNotEmpty) {
          filename = segments.last;
        }
      }
      _controller.setPendingImage(
        PendingImageSelection(
          bytes: bytes,
          filename: filename,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _isGeneratingImage = false);
    }
  }

  Future<void> _pickImageFromGallery() async {
    if (_isBusy) return;
    final image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 100,
    );
    if (!mounted || image == null) return;
    setState(() => _isPickingImage = true);
    try {
      final bytes = await image.readAsBytes();
      final exifMeta = await readExifPhotoMetadataFromBytes(bytes);
      _controller.setPendingImage(
        PendingImageSelection(
          bytes: bytes,
          filename: image.name,
          photoCreatedAt: exifMeta.photoCreatedAt,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(
          context, '${AppLocalizations.of(context)!.createImagePickError}: $e');
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  String _buildCloseMessage({
    required bool imageUpdated,
    required List<String> autoGenerateLanguages,
    required List<ManualLemmaUpdate> manualLemmaUpdates,
  }) {
    final hasGeneration =
        autoGenerateLanguages.isNotEmpty || manualLemmaUpdates.isNotEmpty;
    if (!hasGeneration) {
      if (imageUpdated) return 'Image updated.';
      return 'Concept changes saved.';
    }
    final autoCodes = autoGenerateLanguages.map((e) => e.toUpperCase()).join(', ');
    final manualCodes = manualLemmaUpdates
        .map((e) => e.languageCode.toUpperCase())
        .toSet()
        .join(', ');
    final imagePrefix = imageUpdated ? 'Image updated. ' : '';
    if (autoCodes.isNotEmpty && manualCodes.isNotEmpty) {
      return '${imagePrefix}Updating full lemmas (phrase, IPA, description, audio) for: $autoCodes. Using your custom phrase and refreshing IPA, description, and audio for: $manualCodes.';
    }
    if (autoCodes.isNotEmpty) {
      return '${imagePrefix}Updating full lemmas (phrase, IPA, description, audio) for: $autoCodes.';
    }
    return '${imagePrefix}Using your custom phrase and refreshing IPA, description, and audio for: $manualCodes.';
  }

  Widget _buildImageEditor(BuildContext context) {
    final pending = _controller.pendingImageSelection;
    Widget preview;
    if (pending != null) {
      preview = ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          pending.bytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        ),
      );
    } else {
      preview = ConceptImageWidget(
        item: widget.item,
        showEditButtons: false,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final imageSize = math.min(constraints.maxWidth * 0.5, 300.0);
        return Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: imageSize,
            height: imageSize,
            child: Stack(
              children: [
                Positioned.fill(child: preview),
                Positioned(
                  top: 8,
                  right: 4,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildImageOverlayButton(
                        icon: Icons.auto_awesome,
                        onTap: _isBusy ? null : _generateImageFromCaption,
                        isLoading: _isGeneratingImage,
                      ),
                      const SizedBox(width: 4),
                      _buildImageOverlayButton(
                        icon: Icons.photo_library,
                        onTap: _isBusy ? null : _pickImageFromGallery,
                        isLoading: _isPickingImage,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildImageOverlayButton({
    required IconData icon,
    required VoidCallback? onTap,
    bool isLoading = false,
  }) {
    final isDisabled = onTap == null || isLoading;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: isDisabled ? null : onTap,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: isDisabled
                ? Colors.black.withValues(alpha: 0.2)
                : Colors.black.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(4),
          ),
          child: isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : Icon(
                  icon,
                  color: isDisabled
                      ? Colors.white.withValues(alpha: 0.5)
                      : Colors.white,
                  size: 18,
                ),
        ),
      ),
    );
  }

  Widget _buildLanguageRows(BuildContext context) {
    if (_controller.languageLemmaStates.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final state in _controller.languageLemmaStates) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 72,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 0, right: 4),
                          child: LanguageFlagWidget(
                              languageCode: state.languageCode, size: 25),
                        ),
                        Transform.translate(
                          offset: const Offset(0, 0),
                          child: Checkbox(
                            value: state.autogenerate,
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onChanged: _isBusy
                                ? null
                                : (value) {
                                    _controller.setLanguageAutogenerate(
                                      state.languageCode,
                                      value ?? true,
                                    );
                                  },
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Autogenerate',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            height: 1.0,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: state.phraseController,
                  enabled: !_isBusy && !state.autogenerate,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Lemma phrase',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildImageEditor(context),
            const SizedBox(height: 16),
            // Term field (caption)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller.termController,
              builder: (context, value, _) {
                const maxTerm = 200;
                final len = value.text.length;
                return TextField(
                  controller: _controller.termController,
                  maxLength: maxTerm,
                  textCapitalization: TextCapitalization.sentences,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)!.createCaptionLabel,
                    hintText: AppLocalizations.of(context)!
                        .createEditConceptCaptionHint,
                    border: const OutlineInputBorder(),
                    counterText: len >= maxTerm ? '$len / $maxTerm' : '',
                  ),
                  enabled: !_isBusy,
                );
              },
            ),
            // Phrase-changed quota info (only when term differs from original)
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller.termController,
              builder: (context, value, _) {
                final phraseChanged =
                    value.text.trim() != (widget.item.conceptTerm ?? '').trim();
                final shouldCheckQuota =
                    phraseChanged && _hasAutogenerateEnabled;
                if (!shouldCheckQuota) return const SizedBox.shrink();
                if (!phraseChanged) return const SizedBox.shrink();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted &&
                      !_quotaLoading &&
                      !_quotaLoadedForPhraseChange) {
                    _loadQuotaForPhraseChange();
                  }
                });
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _remainingToday != null && _remainingToday! <= 0
                            ? Theme.of(context).colorScheme.errorContainer
                            : Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _remainingToday != null && _remainingToday! <= 0
                                ? Icons.warning_amber_rounded
                                : Icons.info_outline,
                            size: 20,
                            color: _remainingToday != null &&
                                    _remainingToday! <= 0
                                ? Theme.of(context).colorScheme.onErrorContainer
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.7),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _quotaLoading
                                ? Text(
                                    AppLocalizations.of(context)!
                                        .commonCheckingQuota,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface
                                              .withValues(alpha: 0.7),
                                        ),
                                  )
                                : _remainingToday != null &&
                                        _remainingToday! <= 0
                                    ? Text(
                                        AppLocalizations.of(context)!
                                            .createEditQuotaExceededMessage,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onErrorContainer,
                                            ),
                                      )
                                    : _remainingToday != null
                                        ? Text(
                                            _dailyLimit != null
                                                ? AppLocalizations.of(context)!
                                                    .createEditQuotaInfoWithLimit(
                                                        _remainingToday
                                                            .toString(),
                                                        _dailyLimit.toString())
                                                : AppLocalizations.of(context)!
                                                    .createEditQuotaInfoNoLimit(
                                                        _remainingToday
                                                            .toString()),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                      .withValues(alpha: 0.8),
                                                ),
                                          )
                                        : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 2),
            Theme(
              data: Theme.of(context).copyWith(
                dividerColor: Colors.transparent,
              ),
              child: ExpansionTile(
                dense: true,
                visualDensity: const VisualDensity(vertical: -3),
                minTileHeight: 32,
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                collapsedShape: const Border(),
                trailing: const SizedBox.shrink(),
                onExpansionChanged: (expanded) {
                  setState(() => _isAdvancedExpanded = expanded);
                },
                title: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocalizations.of(context)!.createAdvancedLabel,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _isAdvancedExpanded
                          ? Icons.keyboard_arrow_down
                          : Icons.keyboard_arrow_right,
                      size: 18,
                    ),
                  ],
                ),
                children: [
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller.descriptionController,
                    builder: (context, value, _) {
                      const maxDescription = 500;
                      final len = value.text.length;
                      return TextField(
                        controller: _controller.descriptionController,
                        maxLength: maxDescription,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 5,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context)!
                              .createDescriptionLabel,
                          hintText: AppLocalizations.of(context)!
                              .createEditConceptDescriptionHint,
                          border: const OutlineInputBorder(),
                          counterText: len >= maxDescription
                              ? '$len / $maxDescription'
                              : '',
                        ),
                        enabled: !_isBusy,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _controller.attributionController,
                    builder: (context, value, _) {
                      const maxAttribution = 200;
                      final len = value.text.length;
                      return TextField(
                        controller: _controller.attributionController,
                        maxLength: maxAttribution,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: AppLocalizations.of(context)!
                              .createAttributionLabel,
                          hintText: AppLocalizations.of(context)!
                              .createAttributionHint,
                          border: const OutlineInputBorder(),
                          counterText: len >= maxAttribution
                              ? '$len / $maxAttribution'
                              : '',
                        ),
                        enabled: !_isBusy,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    AppLocalizations.of(context)!.navTopicIslands,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6),
                        ),
                  ),
                  const SizedBox(height: 8),
                  _buildTopicButtons(context),
                  const SizedBox(height: 12),
                  Text(
                    AppLocalizations.of(context)!.createPhotoDateAndTimeLabel,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6),
                        ),
                  ),
                  const SizedBox(height: 8),
                  _buildPhotoDateTimeField(context),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _buildLanguageRows(context),

            // Error message
            if (_controller.errorMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _controller.errorMessage!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildFooter(BuildContext context) {
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + keyboardInset),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _controller.termController,
        builder: (context, termValue, _) {
          final phraseChanged =
              termValue.text.trim() != (widget.item.conceptTerm ?? '').trim();
          final saveDisabled = phraseChanged &&
              _hasAutogenerateEnabled &&
              _remainingToday != null &&
              _remainingToday! <= 0;
          return ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              if (_isBusy) {
                return Row(
                  children: [
                    TextButton(
                      onPressed: null,
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
                      child: const Text('Delete card'),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(
                          const EditResult(
                              success: false,
                              phraseChanged: false,
                              hadLemmaMutations: false)),
                      child: Text(
                          AppLocalizations.of(context)!.commonCancelButton),
                    ),
                    const SizedBox(width: 8),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.0),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  TextButton(
                    onPressed: _handleDeleteCard,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: const Text('Delete card'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(const EditResult(
                        success: false,
                        phraseChanged: false,
                        hadLemmaMutations: false)),
                    child:
                        Text(AppLocalizations.of(context)!.commonCancelButton),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: saveDisabled ? null : _handleSave,
                    child: Text(AppLocalizations.of(context)!.commonSaveButton),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scrollController = widget.scrollController;
    final keyboardInset = MediaQuery.of(context).viewInsets.bottom;
    if (scrollController != null) {
      // Bottom drawer layout (same pattern as other drawers)
      return LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxHeight;
          return Container(
            height: height,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                  child: Row(
                    children: [
                      Text(
                        AppLocalizations.of(context)!.createEditConceptTitle,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(context).pop(
                            const EditResult(
                                success: false,
                                phraseChanged: false,
                                hadLemmaMutations: false)),
                      ),
                    ],
                  ),
                ),
                // Content
                Flexible(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => FocusScope.of(context).unfocus(),
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        16,
                        16,
                        16 + keyboardInset + 72,
                      ),
                      child: _buildContent(context),
                    ),
                  ),
                ),
                _buildFooter(context),
              ],
            ),
          );
        },
      );
    }
    // Legacy dialog layout (when no scrollController)
    return Dialog(
      insetPadding:
          const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    AppLocalizations.of(context)!.createEditConceptTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(const EditResult(
                        success: false,
                        phraseChanged: false,
                        hadLemmaMutations: false)),
                    tooltip: AppLocalizations.of(context)!.aboutClose,
                  ),
                ],
              ),
            ),
            Flexible(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => FocusScope.of(context).unfocus(),
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    16 + keyboardInset + 72,
                  ),
                  child: _buildContent(context),
                ),
              ),
            ),
            const Divider(height: 1),
            _buildFooter(context),
          ],
        ),
      ),
    );
  }
}

/// Shows the edit concept UI as a bottom drawer (same pattern as concept drawer, filter sheet, etc.).
Future<EditResult?> showEditConceptDrawer(
  BuildContext context,
  PairedDictionaryItem item, {
  Future<void> Function(PairedDictionaryItem item)? onDelete,
}) {
  return showModalBottomSheet<EditResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => EditConceptScreen(
        item: item,
        scrollController: scrollController,
        onDelete: onDelete,
      ),
    ),
  );
}
