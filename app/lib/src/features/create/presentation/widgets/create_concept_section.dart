import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/kind_suggestion_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/run_with_error_snackbar.dart';
import 'package:archipelago/src/features/create/data/image_service.dart';
import 'package:archipelago/src/features/create/domain/selected_image_data.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_concept_title_row.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_selection_card.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_topic_chips_row.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';

import 'package:archipelago/src/features/create/presentation/widgets/create_cards_button.dart';

part 'create_concept_section_models.dart';
part 'create_concept_section_slot_coordinator.dart';
part 'create_concept_section_tutorial_coordinator.dart';
part 'create_concept_section_image_actions.dart';

class CreateConceptSection extends StatefulWidget {
  final CardKind kind;
  final void Function()? onNavigateToProfile;
  final void Function()? onNavigateToCards;
  final VoidCallback? onDismiss;

  const CreateConceptSection({
    super.key,
    required this.kind,
    this.onNavigateToProfile,
    this.onNavigateToCards,
    this.onDismiss,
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

  /// Slot indices currently generating image from caption; empty when none.
  final Set<int> _generatingImageSlotIndices = {};

  /// One set of controllers per slot; length must match controller.slotCount.
  final List<_SlotControllers> _slotControllers = [];

  /// True from a Create tap until its result is applied to the form.
  bool _isSubmitting = false;
  late final CreateConceptController _controller;
  AuthProvider? _authProvider;

  /// False when free-tier AI image/caption limit is 0 (hides generate controls).
  bool _aiImageCaptionEnabled = false;

  /// State for the create drawer: incomplete slot count and whether create is allowed.
  final ValueNotifier<CreateDrawerState> _createDrawerState = ValueNotifier(
      const CreateDrawerState(
          incompleteCount: 0, canCreate: false, isOnline: true));

  void _mutateCreateSectionState(VoidCallback fn) => setState(fn);

  @override
  void initState() {
    super.initState();
    _authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider =
        Provider.of<LanguagesProvider>(context, listen: false);
    _controller = CreateConceptController(
        _authProvider!, topicsProvider, languagesProvider, kind: widget.kind);

    _slotControllers.add(_SlotControllers());
    _slotControllers[0].termFocusNode.canRequestFocus = false;
    _slotControllers[0].termFocusNode.addListener(_onFirstSlotFocusChanged);
    _slotControllers[0].term.addListener(_onSlotContentChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.initialize();
      _updateCreateDrawerState();
      unawaited(_refreshAiImageCaptionAvailability());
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

  void _onAuthChanged() {
    // TopicsProvider already reloads on auth; controller syncs via _onTopicsChanged.
    // Do not call loadTopics() here to avoid a second topics fetch.
    unawaited(_refreshAiImageCaptionAvailability());
  }

  Future<void> _refreshAiImageCaptionAvailability() async {
    final limits = await PlatformLimitsService.getLimits();
    final user = _authProvider?.currentUser;
    if (!mounted) return;
    final enabled = aiImageCaptionEnabledForUser(
      isAdmin: user?.isAdmin == true,
      isSubscriber: user?.isSubscriber == true,
      limits: limits,
    );
    if (enabled == _aiImageCaptionEnabled) return;
    setState(() => _aiImageCaptionEnabled = enabled);
  }

  @override
  void dispose() {
    _createDrawerState.dispose();
    _removeTutorialOverlay();
    _controller.removeListener(_onControllerChanged);
    _authProvider?.removeListener(_onAuthChanged);
    if (_slotControllers.isNotEmpty) {
      _slotControllers[0]
          .termFocusNode
          .removeListener(_onFirstSlotFocusChanged);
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
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (!_controller.isLoggedIn) return;
    if (_controller.slotCount >= _controller.maxSlotsForCreate) {
      final isSubscriber = _authProvider?.currentUser?.isSubscriber ?? false;
      if (_controller.isDailyQuotaLimitingSlots) {
        final remaining = _controller.cardsRemainingToday ?? 0;
        if (remaining == 0) {
          if (!isSubscriber) {
            showPremiumComparisonDrawer(context, source: 'create_limit');
          } else {
            AppSnackbar.showError(
              context,
              l10n.createEditQuotaExceededMessage,
            );
          }
        } else {
          AppSnackbar.showError(
            context,
            l10n.createEditQuotaInfoNoLimit(remaining),
          );
        }
      } else if (!isSubscriber) {
        showPremiumComparisonDrawer(context, source: 'create_limit');
      } else {
        AppSnackbar.showSuccess(
          context,
          l10n.createMaxCardsPerBatchHint,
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
    if (_isSubmitting) return;
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    final inputs = <CardCreateInput>[];
    // The slot behind each input, to clear only the ones that were created.
    final inputSlots = <({_SlotControllers texts, CardSlotData slot})>[];
    for (var i = 0;
        i < _slotControllers.length && i < _controller.slotCount;
        i++) {
      final term = _slotControllers[i].term.text.trim();
      if (term.isEmpty) continue;
      final slot = _controller.slotAt(i);
      inputSlots.add((texts: _slotControllers[i], slot: slot));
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
        AppSnackbar.showError(context, l10n.createCaptionRequired);
      }
      return;
    }

    final processingStore =
        Provider.of<CardProcessingStore>(context, listen: false);
    final refreshBridge =
        Provider.of<PendingCardsRefreshBridge>(context, listen: false);
    // Generation ends after this section is gone; capture what it needs.
    final userCardsRefresh =
        Provider.of<UserCardsDataRefreshNotifier>(context, listen: false);
    final userId =
        Provider.of<AuthProvider>(context, listen: false).currentUser?.id;
    final languagesToShow = _controller.selectedLanguages.isNotEmpty
        ? List<String>.from(_controller.selectedLanguages)
        : ['en'];
    final topics = _controller.selectedTopics
        .map((t) => {'id': t.id, 'name': t.name, 'icon': t.icon})
        .toList();
    final kind = widget.kind;
    _controller.onCardSetupSettled = context.read<KindSuggestionProvider>().refresh;
    _controller.onCardSetupPartialUpdate = (int conceptId) async {
      await refreshBridge.notifyConceptPartialUpdate(kind, conceptId);
    };
    _controller.onLemmaGenerationComplete = (
      int conceptId,
      Map<String, bool>? languageVisibility,
      List<String>? languagesToShow,
    ) async {
      await refreshBridge.notifyConceptReady(kind, conceptId);
      userCardsRefresh.request(userId: userId);
    };

    // Held until the form is reset, so a second tap cannot create these again.
    _mutateCreateSectionState(() => _isSubmitting = true);
    try {
      final result = await _controller.createConcepts(inputs);
      _applyCreateResult(result, inputs, inputSlots,
          processingStore: processingStore,
          refreshBridge: refreshBridge,
          userId: userId,
          kind: kind,
          topics: topics,
          languagesToShow: languagesToShow);
    } finally {
      if (mounted) _mutateCreateSectionState(() => _isSubmitting = false);
    }
  }

  void _applyCreateResult(
    CreateConceptResult result,
    List<CardCreateInput> inputs,
    List<({_SlotControllers texts, CardSlotData slot})> inputSlots, {
    required CardProcessingStore processingStore,
    required PendingCardsRefreshBridge refreshBridge,
    required int? userId,
    required CardKind kind,
    required List<Map<String, dynamic>> topics,
    required List<String> languagesToShow,
  }) {
    if (result.alreadyInProgress) return;
    if (!result.success) {
      _controller.onLemmaGenerationComplete = null;
      _controller.onCardSetupPartialUpdate = null;
      if (mounted) {
        AppSnackbar.showError(
            context,
            result.message ??
                AppLocalizations.of(context)!.createFailedToCreateConcept);
      }
      return;
    }

    // A later card failed: the created ones go, the rest stay for a retry.
    final createdCount = result.createdCount.clamp(0, inputs.length);
    final partial = createdCount < inputs.length;
    if (partial && mounted) {
      AppSnackbar.showError(
          context,
          result.message ??
              AppLocalizations.of(context)!.createFailedToCreateConcept);
    } else if (result.warningMessage != null && mounted) {
      AppSnackbar.showWarning(context, result.warningMessage!);
    }

    final conceptIds = result.conceptIds ?? <int>[];
    if (conceptIds.isNotEmpty) {
      for (var i = 0; i < conceptIds.length && i < inputs.length; i++) {
        final input = inputs[i];
        final conceptId = conceptIds[i];
        Uint8List? localBytes;
        if (input.image != null) {
          localBytes = Uint8List.fromList(input.image!.bytes);
        }
        processingStore.registerPendingCreation(
          PendingCardSnapshot(
            conceptId: conceptId,
            userId: userId,
            kind: kind,
            conceptTerm: input.term.trim(),
            conceptDescription: input.description,
            conceptAttribution: input.attribution,
            photoCreatedAt: input.photoCreatedAt,
            topics: topics,
            languagesToShow: languagesToShow,
          ),
          localImageBytes: localBytes,
        );
        final chrome = processingStore.chromeFor(conceptId);
        if (chrome != null) {
          refreshBridge.notifyRegisterPendingChrome(chrome);
        }
      }
      if (!partial) widget.onNavigateToCards?.call();
    }
    if (!mounted) return;
    if (partial) {
      final created = inputSlots.take(createdCount).toList();
      _mutateCreateSectionState(() {
        for (final entry in created) {
          if (_slotControllers.remove(entry.texts)) entry.texts.dispose();
        }
        _controller.removeSlots(created.map((e) => e.slot));
      });
      return;
    }
    _controller.clearAllSlots();
    for (final sc in _slotControllers) {
      sc.term.clear();
      sc.description.clear();
      sc.attribution.clear();
    }
    setState(() {});
  }

  static const double _selectionCardWidth = 320;
  static const double _plusCardWidth = 48;
  static const double _gapBetweenCards = 8;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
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
                  onDismiss: widget.onDismiss,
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
                          final cardWidth =
                              singleCardWidth.clamp(0.0, _selectionCardWidth);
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
                                    if (i > 0)
                                      const SizedBox(width: _gapBetweenCards),
                                    SizedBox(
                                      width: cardWidth,
                                      child: CreateSelectionCard(
                                        slotIndex: i,
                                        controller: _controller,
                                        termController:
                                            _slotControllers[i].term,
                                        descriptionController:
                                            _slotControllers[i].description,
                                        attributionController:
                                            _slotControllers[i].attribution,
                                        termFocusNode:
                                            _slotControllers[i].termFocusNode,
                                        imageKey:
                                            i == 0 ? _tutorialImageKey : null,
                                        captionKey:
                                            i == 0 ? _tutorialCaptionKey : null,
                                        skipCaptionValidation: true,
                                        // The generating spinners are kept by slot index.
                                        canRemove: _controller.slotCount > 1 &&
                                            _generatingCaptionSlotIndices
                                                .isEmpty &&
                                            _generatingImageSlotIndices.isEmpty,
                                        onRemove: () {
                                          setState(() {
                                            _slotControllers
                                                .removeAt(i)
                                                .dispose();
                                            _controller.removeSlot(i);
                                          });
                                        },
                                        onSlotsInserted: () {
                                          WidgetsBinding.instance
                                              .addPostFrameCallback((_) {
                                            if (!mounted ||
                                                !_scrollController.hasClients) {
                                              return;
                                            }
                                            _scrollController.animateTo(
                                              _scrollController
                                                  .position.maxScrollExtent,
                                              duration: const Duration(
                                                  milliseconds: 300),
                                              curve: Curves.easeOut,
                                            );
                                          });
                                        },
                                        onAtImageLimitTap: () {
                                          final isSubscriber = _authProvider
                                                  ?.currentUser?.isSubscriber ??
                                              false;
                                          if (!isSubscriber) {
                                            showPremiumComparisonDrawer(context, source: 'create_limit');
                                          } else {
                                            AppSnackbar.showSuccess(
                                              context,
                                              AppLocalizations.of(context)!
                                                  .createMaxCardsPerBatchHint,
                                            );
                                          }
                                        },
                                        onGenerateCaptionTap:
                                            _aiImageCaptionEnabled
                                                ? _showGenerateCaptionChoice
                                                : null,
                                        onGenerateImageTap:
                                            _aiImageCaptionEnabled
                                                ? _handleGenerateImageFromCaption
                                                : null,
                                        isGeneratingCaptionForThisSlot:
                                            _generatingCaptionSlotIndices
                                                .contains(i),
                                        isGeneratingImageForThisSlot:
                                            _generatingImageSlotIndices
                                                .contains(i),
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
                        child: CreateTopicChipsRow(
                          topics: _controller.topics,
                          selectedTopicIds: _controller.selectedTopics
                              .map((topic) => topic.id)
                              .toSet(),
                          isLoading: _controller.isLoadingTopics,
                          enabled: _controller.isLoggedIn,
                          onTopicPressed: (topic) =>
                              _controller.setSelectedTopic(topic),
                          onTopicLongPressed: _openTopicDrawer,
                          onAddTopicPressed: _openCreateTopicDrawer,
                          onManagePressed: _openManageTopicDecks,
                        ),
                      ),
                      const SizedBox(height: 16),
                      RepaintBoundary(
                        key: _tutorialCreateButtonKey,
                        child: CreateCardsButton(
                          slotCount: _controller.slotCount,
                          busy: _controller.isCreatingConcept || _isSubmitting,
                          onPressed: () {
                            FocusScope.of(context).unfocus();
                            unawaited(_onCreatePressed(context));
                          },
                        ),
                      ),
                      if (!isOnline) ...[
                        const SizedBox(height: 12),
                        OfflineInlineHint(
                          message: l10n.offlineReconnectToContinue,
                        ),
                      ],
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
    final tooltipMessage = atLimit
        ? (_controller.isDailyQuotaLimitingSlots
            ? ((_controller.cardsRemainingToday ?? 0) == 0
                ? l10n.createEditQuotaExceededMessage
                : l10n.createEditQuotaInfoNoLimit(
                    _controller.cardsRemainingToday!))
            : l10n.createMaxCardsPerBatchHint)
        : null;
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
    if (atLimit && tooltipMessage != null) {
      return Tooltip(
        message: tooltipMessage,
        child: child,
      );
    }
    return child;
  }

  Future<void> _openTopicDrawer(Topic topic) async {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    final currentUser =
        Provider.of<AuthProvider>(context, listen: false).currentUser;
    if (currentUser == null) return;
    final latestTopic = await TopicService.getTopic(topic.id);
    if (!mounted) return;
    showTopicDrawer(
      context: context,
      topic: latestTopic ?? topic,
      currentUser: currentUser,
      onTopicUpdated: (_) {
        unawaited(_controller.loadTopics());
      },
    );
  }

  void _openCreateTopicDrawer() {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (!_controller.isLoggedIn) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    showCreateTopicDialog(
      context,
      kind: widget.kind,
      isSubscriber: auth.currentUser?.isSubscriber ?? false,
      onOpenPremiumDrawer: () {
        Navigator.of(context).pop();
        showPremiumComparisonDrawer(context, source: 'deck_limit');
      },
    );
  }

  void _openManageTopicDecks() {
    final l10n = AppLocalizations.of(context)!;
    final isOnline =
        Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (!_controller.isLoggedIn) return;
    showCommunityDecksDrawer(context, kind: widget.kind);
  }

  Future<void> _onCreatePressed(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    _updateCreateDrawerState();
    final state = _createDrawerState.value;
    if (!state.isOnline) {
      if (mounted) {
        AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      }
      return;
    }
    if (!_controller.isLoggedIn) {
      if (mounted) {
        AppSnackbar.showError(context, l10n.createLoggedOutCaption);
      }
      return;
    }
    if (state.incompleteCount > 0) {
      final c = state.incompleteCount;
      if (mounted) {
        AppSnackbar.showError(
          context,
          l10n.createDrawerIncompleteSlots(c),
        );
      }
      return;
    }
    if (_controller.isCreatingConcept || _isSubmitting) return;
    await _handleCreateCards();
  }
}
