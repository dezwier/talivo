import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/create/data/image_service.dart';
import 'create_concept_title_row.dart';
import 'create_selection_card.dart';
import 'create_topic_chips_row.dart';

/// Holds text controllers and focus node for one slot.
class _SlotControllers {
  final TextEditingController term;
  final TextEditingController description;
  final TextEditingController attribution;
  final FocusNode termFocusNode;
  _SlotControllers()
      : term = TextEditingController(),
        description = TextEditingController(),
        attribution = TextEditingController(),
        termFocusNode = FocusNode();
  void dispose() {
    term.dispose();
    description.dispose();
    attribution.dispose();
    termFocusNode.dispose();
  }
}

class CreateConceptSection extends StatefulWidget {
  final void Function()? onNavigateToProfile;

  const CreateConceptSection({
    super.key,
    this.onNavigateToProfile,
  });

  @override
  State<CreateConceptSection> createState() => _CreateConceptSectionState();
}

class _CreateConceptSectionState extends State<CreateConceptSection> {
  final _formKey = GlobalKey<FormState>();
  final _tutorialImageKey = GlobalKey();
  final _tutorialCaptionKey = GlobalKey();
  final _tutorialTopicsKey = GlobalKey();
  final _tutorialCreateButtonKey = GlobalKey();
  final _scrollController = ScrollController();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  /// Slot indices currently being generated; empty when none.
  final Set<int> _generatingCaptionSlotIndices = {};

  /// One set of controllers per slot; length must match controller.slotCount.
  final List<_SlotControllers> _slotControllers = [];
  late final CreateConceptController _controller;
  AuthProvider? _authProvider;

  @override
  void initState() {
    super.initState();
    _authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _controller = CreateConceptController(_authProvider!, topicsProvider, languagesProvider);

    _slotControllers.add(_SlotControllers());
    _slotControllers[0].termFocusNode.canRequestFocus = false;
    _slotControllers[0].termFocusNode.addListener(_onFirstSlotFocusChanged);
    _slotControllers[0].term.addListener(_onSlotContentChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.initialize();
    });

    _authProvider!.addListener(_onAuthChanged);
    _controller.addListener(_onControllerChanged);
  }

  void _onFirstSlotFocusChanged() {
    if (!_slotControllers[0].termFocusNode.hasFocus) {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted && !_slotControllers[0].termFocusNode.hasFocus) {
          _slotControllers[0].termFocusNode.canRequestFocus = false;
        }
      });
    }
  }

  void _onSlotContentChanged() {
    if (mounted) setState(() {});
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final n = _controller.slotCount;
    while (_slotControllers.length < n) {
      final sc = _SlotControllers();
      if (_slotControllers.isEmpty) {
        sc.termFocusNode.canRequestFocus = false;
        sc.termFocusNode.addListener(_onFirstSlotFocusChanged);
      }
      sc.term.addListener(_onSlotContentChanged);
      _slotControllers.add(sc);
    }
    while (_slotControllers.length > n) {
      _slotControllers.removeLast().dispose();
    }
    setState(() {});
  }

  void _onAuthChanged() {
    // TopicsProvider already reloads on auth; controller syncs via _onTopicsChanged.
    // Do not call loadTopics() here to avoid a second topics fetch.
  }

  Future<void> _handleDrawerEdit(PairedDictionaryItem? item, void Function()? onEditDoneWithoutRegen) async {
    if (item == null || !mounted) return;
    final result = await showEditConceptDrawer(context, item);
    if (result?.success != true || !mounted) return;
    if (result!.phraseChanged) {
      if (mounted) {
        AppSnackbar.showSuccessShort(context, AppLocalizations.of(context)!.createNotifiedWhenCardUpdated);
      }
      final processingStore = Provider.of<CardProcessingStore>(context, listen: false);
      Navigator.of(context).pop(); // close drawer immediately
      processingStore.addEditInProgress(item.conceptId);
      runPostEditRegenAndAudio(item).then((_) {
        if (mounted) {
          Provider.of<UserNotificationStore>(context, listen: false).refresh();
        }
      }).whenComplete(() {
        processingStore.removeEditInProgress(item.conceptId);
      });
    } else {
      onEditDoneWithoutRegen?.call();
      if (mounted) {
        AppSnackbar.showSuccessShort(context, AppLocalizations.of(context)!.createChangesSaved);
      }
    }
  }

  Future<void> _handleDrawerDelete(PairedDictionaryItem? item) async {
    if (item == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );
    if (confirmed != true || !mounted) return;
    try {
      await DictionaryService.instance.deleteConcept(conceptId: item.conceptId);
      if (mounted) {
        Navigator.of(context).pop(); // Close concept drawer
        AppSnackbar.showSuccess(context, AppLocalizations.of(context)!.createConceptDeletedSuccessfully);
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.showError(context, AppLocalizations.of(context)!.createFailedToDeleteConcept(e.toString()));
      }
    }
  }

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startCreateTutorial() {
    _tutorialStep = 0;
    _showTutorialStep();
  }

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final l10n = AppLocalizations.of(context)!;
    final config = TutorialStepConfig(
      messages: [
        l10n.createTutorialIntro,
        l10n.createTutorialImage,
        l10n.createTutorialCaption,
        l10n.createTutorialTopics,
        l10n.createTutorialButton,
      ],
      keys: [_tutorialImageKey, _tutorialCaptionKey, _tutorialTopicsKey, _tutorialCreateButtonKey],
    );
    if (_tutorialStep > 0 && _tutorialStep > config.keys.length) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        setState(() {
          _tutorialStep = newStep;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  @override
  void dispose() {
    _removeTutorialOverlay();
    _controller.removeListener(_onControllerChanged);
    _authProvider?.removeListener(_onAuthChanged);
    if (_slotControllers.isNotEmpty) {
      _slotControllers[0].termFocusNode.removeListener(_onFirstSlotFocusChanged);
    }
    for (final sc in _slotControllers) {
      sc.dispose();
    }
    _slotControllers.clear();
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onPlusTapped() {
    if (!_controller.isLoggedIn) return;
    if (_controller.slotCount >= _controller.maxSlotsForCreate) {
      final isSubscriber = _authProvider?.currentUser?.isSubscriber ?? false;
      if (!isSubscriber) {
        showPremiumComparisonDrawer(context);
      } else {
        AppSnackbar.showSuccess(
          context,
          AppLocalizations.of(context)!.createMaxCardsPerBatchHint,
        );
      }
      return;
    }
    _controller.addSlot();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _handleCreateCards() async {
    final inputs = <CardCreateInput>[];
    for (var i = 0; i < _slotControllers.length && i < _controller.slotCount; i++) {
      final term = _slotControllers[i].term.text.trim();
      if (term.isEmpty) continue;
      final slot = _controller.slotAt(i);
      DateTime? photoCreatedAt;
      if (slot.cachedExifMetadata?.photoCreatedAt != null) {
        photoCreatedAt = slot.cachedExifMetadata!.photoCreatedAt;
      }
      inputs.add(CardCreateInput(
        term: term,
        description: _slotControllers[i].description.text.trim().isEmpty
            ? null
            : _slotControllers[i].description.text.trim(),
        attribution: _slotControllers[i].attribution.text.trim().isEmpty
            ? null
            : _slotControllers[i].attribution.text.trim(),
        image: slot.image,
        photoCreatedAt: photoCreatedAt,
      ));
    }
    if (inputs.isEmpty) {
      if (mounted) {
        AppSnackbar.showError(
            context, AppLocalizations.of(context)!.createCaptionRequired);
      }
      return;
    }

    final processingStore = Provider.of<CardProcessingStore>(context, listen: false);
    _controller.onLemmaGenerationComplete = (
      int conceptId,
      Map<String, bool>? languageVisibility,
      List<String>? languagesToShow,
    ) {
      processingStore.removeEditInProgress(conceptId);
      if (mounted) {
        Provider.of<UserNotificationStore>(context, listen: false).refresh();
      }
    };

    final result = await _controller.createConcepts(inputs);

    if (!result.success) {
      _controller.onLemmaGenerationComplete = null;
      if (mounted) {
        AppSnackbar.showError(
            context, result.message ?? AppLocalizations.of(context)!.createFailedToCreateConcept);
      }
      return;
    }

    if (mounted) {
      final l10n = AppLocalizations.of(context)!;
      final count = result.conceptIds?.length ?? 1;
      final willNotify = _controller.selectedLanguages.isNotEmpty;
      final notifyText = willNotify
          ? l10n.createNotifyWhenCardReady
          : l10n.createCardAvailableInDictionarySoon;
      final remaining = result.cardsRemainingToday;
      final message = remaining != null
          ? '$notifyText ${l10n.createCardsRemainingToday(remaining.toString())}'
          : notifyText;
      AppSnackbar.showSuccess(
          context,
          count > 1
              ? '${l10n.createCardsCreated(count.toString())} $message'
              : message);
    }

    if (result.warningMessage != null && mounted) {
      AppSnackbar.showWarning(context, result.warningMessage!);
    }

    if (result.conceptId != null) {
      processingStore.addEditInProgress(result.conceptId!);
    }
    if (result.conceptId != null && _controller.selectedLanguages.isEmpty) {
      if (mounted) {
        showConceptDrawer(
          context,
          conceptId: result.conceptId!,
          languageVisibility: result.languageVisibility,
          languagesToShow: result.languagesToShow,
          onEdit: (item, onEditDoneWithoutRegen) =>
              _handleDrawerEdit(item, onEditDoneWithoutRegen),
          onDelete: _handleDrawerDelete,
        );
      }
    }

    _controller.clearAllSlots();
    for (final sc in _slotControllers) {
      sc.term.clear();
      sc.description.clear();
      sc.attribution.clear();
    }
    if (mounted) setState(() {});
  }

  static const double _selectionCardWidth = 320;
  static const double _plusCardWidth = 48;
  static const double _gapBetweenCards = 8;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, child) {
        return LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CreateConceptTitleRow(
                  onStartTutorial: _startCreateTutorial,
                ),
                const SizedBox(height: 12),
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final availableWidth = constraints.maxWidth;
                          final singleCardWidth = availableWidth -
                              _plusCardWidth -
                              _gapBetweenCards;
                          // Use same width for all cards so first and rest match; cap at singleCardWidth so one card + plus fits.
                          final cardWidth = singleCardWidth.clamp(0.0, _selectionCardWidth);
                          return SingleChildScrollView(
                            controller: _scrollController,
                            scrollDirection: Axis.horizontal,
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0;
                                      i < _controller.slotCount &&
                                          i < _slotControllers.length;
                                      i++) ...[
                                    if (i > 0) const SizedBox(width: _gapBetweenCards),
                                    SizedBox(
                                      width: cardWidth,
                                      child: CreateSelectionCard(
                                        slotIndex: i,
                                        controller: _controller,
                                        termController: _slotControllers[i].term,
                                        descriptionController:
                                            _slotControllers[i].description,
                                        attributionController:
                                            _slotControllers[i].attribution,
                                        termFocusNode:
                                            _slotControllers[i].termFocusNode,
                                        imageKey: i == 0 ? _tutorialImageKey : null,
                                        captionKey:
                                            i == 0 ? _tutorialCaptionKey : null,
                                        skipCaptionValidation: true,
                                        canRemove: _controller.slotCount > 1,
                                        onRemove: () {
                                          setState(() {
                                            _slotControllers.removeAt(i).dispose();
                                            _controller.removeSlot(i);
                                          });
                                        },
                                        onSlotsInserted: () {
                                          WidgetsBinding.instance.addPostFrameCallback((_) {
                                            if (!mounted || !_scrollController.hasClients) return;
                                            _scrollController.animateTo(
                                              _scrollController.position.maxScrollExtent,
                                              duration: const Duration(milliseconds: 300),
                                              curve: Curves.easeOut,
                                            );
                                          });
                                        },
                                        onAtImageLimitTap: () {
                                          final isSubscriber =
                                              _authProvider?.currentUser?.isSubscriber ??
                                                  false;
                                          if (!isSubscriber) {
                                            showPremiumComparisonDrawer(context);
                                          } else {
                                            AppSnackbar.showSuccess(
                                              context,
                                              AppLocalizations.of(context)!
                                                  .createMaxCardsPerBatchHint,
                                            );
                                          }
                                        },
                                        onGenerateCaptionTap: _showGenerateCaptionChoice,
                                        isGeneratingCaptionForThisSlot:
                                            _generatingCaptionSlotIndices.contains(i),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: _gapBetweenCards),
                                  SizedBox(
                                    width: _plusCardWidth,
                                    child: _buildPlusCard(context),
                                  ),
                                ],
                              ),
                            ),
                        );
                        },
                      ),
                      const SizedBox(height: 16),
                      RepaintBoundary(
                        key: _tutorialTopicsKey,
                        child: _buildTopicsCard(context),
                      ),
                      const SizedBox(height: 16),
                      RepaintBoundary(
                        key: _tutorialCreateButtonKey,
                        child: _buildCreateCardsButton(context),
                      ),
                      _buildLanguagesMessageBelowCard(context),
                      if (!_controller.isLoggedIn) ...[
                        const SizedBox(height: 16),
                        Center(
                          child: LoginPromptBanner(
                            message: AppLocalizations.of(context)!
                                .createLoggedOutCaption,
                            onTap: widget.onNavigateToProfile,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildPlusCard(BuildContext context) {
    final decoration = BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        width: 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );
    final atLimit = _controller.slotCount >= _controller.maxSlotsForCreate;
    final l10n = AppLocalizations.of(context)!;
    final child = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: _onPlusTapped,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: decoration,
          alignment: Alignment.center,
          child: Icon(
            Icons.add,
            size: 32,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
    if (atLimit) {
      return Tooltip(
        message: l10n.createMaxCardsPerBatchHint,
        child: child,
      );
    }
    return child;
  }

  Widget _buildTopicsCard(BuildContext context) {
    final decoration = BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        width: 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );
    return Container(
      width: double.infinity,
      decoration: decoration,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: CreateTopicChipsRow(
        controller: _controller,
        onAddTopicPressed: () {
          final auth =
              Provider.of<AuthProvider>(context, listen: false);
          showCreateTopicDialog(
            context,
            isSubscriber: auth.currentUser?.isSubscriber ?? false,
            onOpenPremiumDrawer: () {
              Navigator.of(context).pop();
              showPremiumComparisonDrawer(context);
            },
          );
        },
      ),
    );
  }

  Future<void> _showGenerateCaptionChoice(int tappedSlotIndex) async {
    if (!_controller.isLoggedIn || _generatingCaptionSlotIndices.isNotEmpty) return;
    if (_controller.getSlotImage(tappedSlotIndex) == null) {
      AppSnackbar.showError(
        context,
        AppLocalizations.of(context)!.createGenerateCaptionAddImageFirst,
      );
      return;
    }
    // Count slots with image and no caption; if only one, skip the choice dialog.
    final indicesWithoutCaption = <int>[];
    for (var i = 0;
        i < _controller.slotCount && i < _slotControllers.length;
        i++) {
      if (_controller.getSlotImage(i) != null &&
          _slotControllers[i].term.text.trim().isEmpty) {
        indicesWithoutCaption.add(i);
      }
    }
    if (indicesWithoutCaption.length == 1) {
      await _handleGenerateCaptions(onlyForSlotIndex: indicesWithoutCaption[0]);
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final choice = await showDialog<String>(
      context: context,
      barrierColor: Colors.black54,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.createGenerateCaptionDialogTitle,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 20),
              Material(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => Navigator.of(context).pop('this'),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Icon(
                          Icons.image_outlined,
                          size: 24,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            l10n.createGenerateCaptionThisImageOnly,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 22,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Material(
                color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: () => Navigator.of(context).pop('all'),
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    child: Row(
                      children: [
                        Icon(
                          Icons.collections_outlined,
                          size: 24,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            l10n.createGenerateCaptionAllWithoutCaption,
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 22,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    l10n.commonCancelButton,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'this') {
      await _handleGenerateCaptions(onlyForSlotIndex: tappedSlotIndex);
    } else if (choice == 'all') {
      await _handleGenerateCaptions();
    }
  }

  Future<void> _handleGenerateCaptions({int? onlyForSlotIndex}) async {
    if (_generatingCaptionSlotIndices.isNotEmpty || !_controller.isLoggedIn) return;
    final indices = <int>[];
    if (onlyForSlotIndex != null) {
      if (onlyForSlotIndex >= _controller.slotCount ||
          onlyForSlotIndex >= _slotControllers.length ||
          _controller.getSlotImage(onlyForSlotIndex) == null) {
        return;
      }
      indices.add(onlyForSlotIndex);
    } else {
      for (var i = 0;
          i < _controller.slotCount && i < _slotControllers.length;
          i++) {
        if (_controller.getSlotImage(i) != null &&
            _slotControllers[i].term.text.trim().isEmpty) {
          indices.add(i);
        }
      }
      final l10n = AppLocalizations.of(context)!;
      if (indices.isEmpty) {
        AppSnackbar.showError(context, l10n.createGenerateCaptionsNoImages);
        return;
      }
    }

    setState(() => _generatingCaptionSlotIndices.addAll(indices));

    final langCode = _controller.currentUser?.langNative ?? 'en';
    String languageName = langCode;
    for (final lang in _controller.languages) {
      if (lang.code == langCode) {
        languageName = lang.name;
        break;
      }
    }
    final topicParts = <String>[];
    for (final t in _controller.selectedTopics) {
      topicParts.add(t.description?.trim().isNotEmpty == true
          ? t.description!
          : t.name);
    }
    final topicContext = topicParts.isEmpty
        ? ''
        : ' Topic context: ${topicParts.join('; ')}.';
    final contextPrompt =
        'Generate exactly one caption: a single full, natural sentence of 8 to 12 words that describes the image. '
        'The sentence must have at least a subject and a verb and be grammatically complete. '
        'Write in $languageName ($langCode). '
        'Output ONLY this one sentence—no quotes, no prefix, no suffix, no numbering, no extra text.'
        '$topicContext';

    try {
      if (indices.length == 1) {
        final image = _controller.getSlotImage(indices[0])!;
        final caption = await ImageService.generateCaption(
          contextPrompt: contextPrompt,
          bytes: image.bytes,
          filename: image.filename,
        );
        if (!mounted) return;
        final text = caption.trim();
        _slotControllers[indices[0]].term.text = text;
        _slotControllers[indices[0]].term.selection = TextSelection(
          baseOffset: text.length,
          extentOffset: text.length,
        );
      } else {
        final imageList = <({List<int> bytes, String filename})>[];
        for (final i in indices) {
          final image = _controller.getSlotImage(i)!;
          imageList.add((bytes: image.bytes, filename: image.filename));
        }
        final captions = await ImageService.generateCaptions(
          contextPrompt: contextPrompt,
          images: imageList,
        );
        if (!mounted) return;
        for (var j = 0; j < captions.length && j < indices.length; j++) {
          final text = captions[j].trim();
          _slotControllers[indices[j]].term.text = text;
          _slotControllers[indices[j]].term.selection = TextSelection(
            baseOffset: text.length,
            extentOffset: text.length,
          );
        }
      }
    } on NetworkException catch (e) {
      if (mounted) {
        AppSnackbar.showError(context, e.message);
      }
    } on ApiException catch (e) {
      if (mounted) {
        AppSnackbar.showError(context, e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _generatingCaptionSlotIndices.clear());
      }
    }
  }

  Widget _buildCreateCardsButton(BuildContext context) {
    const buttonHeight = 48.0;
    final n = _controller.slotCount;
    bool allSlotsHaveImageAndCaption = n > 0;
    for (var i = 0; i < n && i < _slotControllers.length; i++) {
      if (_slotControllers[i].term.text.trim().isEmpty ||
          _controller.getSlotImage(i) == null) {
        allSlotsHaveImageAndCaption = false;
        break;
      }
    }
    final label = n > 1
        ? AppLocalizations.of(context)!.createCardsButton
        : AppLocalizations.of(context)!.createCardButton;
    final enabled = _controller.isLoggedIn &&
        !_controller.isCreatingConcept &&
        allSlotsHaveImageAndCaption;
    return SizedBox(
      width: double.infinity,
      height: buttonHeight,
      child: ElevatedButton(
        onPressed: enabled ? _handleCreateCards : null,
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: _controller.isCreatingConcept
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor:
                      AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  fontSize: AppTypography.scaleFontSize(16),
                  fontWeight: FontWeight.w600,
                ),
              ),
      ),
    );
  }

  Widget _buildLanguagesMessageBelowCard(BuildContext context) {
    final user = _controller.currentUser;
    if (user == null || _controller.selectedLanguages.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
    );
    final prefix = l10n.createCardCreatedInPrefix;
    final suffix = l10n.createCardCreatedInSuffix;
    final codes = _controller.selectedLanguages;
    final children = <Widget>[
      Text(prefix, style: style),
    ];
    for (var i = 0; i < codes.length; i++) {
      final code = codes.elementAt(i);
      String name = code;
      for (final lang in _controller.languages) {
        if (lang.code == code) {
          name = lang.name;
          break;
        }
      }
      final isLast = i == codes.length - 1;
      children.add(LanguageFlagWidget(languageCode: code, size: 14));
      children.add(const SizedBox(width: 4));
      children.add(Text(isLast ? '$name.' : name, style: style));
      if (!isLast) {
        children.add(Text(' ${l10n.createCardCreatedInConnector} ', style: style));
      }
    }
    children.add(Text(suffix, style: style));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context)
                .colorScheme
                .onSurface
                .withValues(alpha: 0.5),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

