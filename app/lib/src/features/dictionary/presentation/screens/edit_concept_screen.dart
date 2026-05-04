import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/form_field_info_icon.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_delete.dart';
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
part 'edit_concept_background.dart';
part 'edit_concept_screen_ui.dart';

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
  /// Flag + autogenerate checkbox + label; wide enough that “Autogenerate” stays on one line.
  static const double _languageAutogenerateRailWidth = 80;
  static const double _languageLemmaFieldInset =
      _languageAutogenerateRailWidth + 6;

  void _mutateState(VoidCallback fn) => setState(fn);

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
        if (state.hasMissingScriptText) {
          if (!autoGenerateLanguages.contains(state.languageCode)) {
            autoGenerateLanguages.add(state.languageCode);
          }
          continue;
        }
        if (phraseChanged && state.autogenerate) {
          autoGenerateLanguages.add(state.languageCode);
          continue;
        }
        if (!state.autogenerate && state.phraseChanged) {
          final phrase = state.defaultScriptState.textController.text.trim();
          final scriptTexts = <Map<String, String>>[];
          for (final scriptState in state.scriptStates) {
            final text = scriptState.textController.text.trim();
            if (text.isEmpty) continue;
            scriptTexts.add({
              'script_code': scriptState.scriptCode,
              'text': text,
            });
          }
          if (phrase.isNotEmpty) {
            manualLemmaUpdates.add(
              ManualLemmaUpdate(
                languageCode: state.languageCode,
                phrase: phrase,
                cardId: state.cardId,
                scriptTexts: scriptTexts,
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
    final autoCodes =
        autoGenerateLanguages.map((e) => e.toUpperCase()).join(', ');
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

  @override
  Widget build(BuildContext context) {
    final scrollController = widget.scrollController;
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
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: Theme.of(context)
                        .colorScheme
                        .outlineVariant
                        .withValues(alpha: 0.55),
                  ),
                ),
                // Scrollable body (including actions) — keyboard resizes the sheet;
                // scroll to reach fields and buttons instead of lifting the footer.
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
                        16 +
                            MediaQuery.viewPaddingOf(context).bottom +
                            MediaQuery.viewInsetsOf(context).bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildContent(context),
                          _buildFooter(context),
                        ],
                      ),
                    ),
                  ),
                ),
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
                    16 +
                        MediaQuery.viewPaddingOf(context).bottom +
                        MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildContent(context),
                      const Divider(height: 1),
                      _buildFooter(context),
                    ],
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
