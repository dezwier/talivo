import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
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
import 'create_concept_title_row.dart';
import 'create_concept_form_card.dart';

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
  final _termController = TextEditingController();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  final _descriptionController = TextEditingController();
  final _attributionController = TextEditingController();
  final _termFocusNode = FocusNode();

  late final CreateConceptController _controller;
  AuthProvider? _authProvider;

  @override
  void initState() {
    super.initState();
    _authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _controller = CreateConceptController(_authProvider!, topicsProvider, languagesProvider);
    
    // Defer initialization to avoid calling notifyListeners() during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.initialize();
    });
    
    // Listen to auth provider changes to refresh topics
    _authProvider!.addListener(_onAuthChanged);
    
    // Prevent fields from requesting focus automatically
    _termFocusNode.canRequestFocus = false;
    
    // Reset canRequestFocus when focus is lost
    _termFocusNode.addListener(() {
      if (!_termFocusNode.hasFocus) {
        Future.delayed(const Duration(milliseconds: 100), () {
          if (mounted && !_termFocusNode.hasFocus) {
            _termFocusNode.canRequestFocus = false;
          }
        });
      }
    });
    
    // Sync text controllers with controller state
    _termController.addListener(() {
      _controller.setTerm(_termController.text);
    });
    _descriptionController.addListener(() {
      _controller.setDescription(_descriptionController.text);
    });
    _attributionController.addListener(() {
      _controller.setAttribution(_attributionController.text);
    });

    _controller.addListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (_descriptionController.text != _controller.description) {
      _descriptionController.text = _controller.description;
    }
    if (_attributionController.text != _controller.attribution) {
      _attributionController.text = _controller.attribution;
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
      final store = Provider.of<TaskNotificationStore>(context, listen: false);
      final processingStore = Provider.of<CardProcessingStore>(context, listen: false);
      Navigator.of(context).pop(); // close drawer immediately
      processingStore.addEditInProgress(item.conceptId);
      runPostEditRegenAndAudio(item).then((_) {
        if (mounted) {
          store.addCompleted(
            HeavyTaskType.cardEdited,
            payload: {'conceptId': item.conceptId, 'conceptTerm': item.conceptTerm ?? ''},
          );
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
    _termController.dispose();
    _descriptionController.dispose();
    _attributionController.dispose();
    _termFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleCreateConcept() async {
    if (_formKey.currentState!.validate()) {
      final conceptTerm = _termController.text.trim();
      final processingStore = Provider.of<CardProcessingStore>(context, listen: false);
      // When lemma generation completes, remove from processing and add notification
      _controller.onLemmaGenerationComplete = (int conceptId, Map<String, bool>? languageVisibility, List<String>? languagesToShow) {
        processingStore.removeEditInProgress(conceptId);
        if (mounted) {
          Provider.of<TaskNotificationStore>(context, listen: false).addCompleted(
            HeavyTaskType.cardCreated,
            title: AppLocalizations.of(context)!.notificationCardReady,
            payload: {'conceptId': conceptId, 'conceptTerm': conceptTerm},
          );
          // Refresh server notifications so the new card_ready appears and bell badge updates (cross-platform).
          Provider.of<UserNotificationStore>(context, listen: false).refresh();
        }
      };

      final result = await _controller.createConcept();

      if (!result.success) {
        _controller.onLemmaGenerationComplete = null;
        if (mounted) {
          AppSnackbar.showError(context, result.message ?? AppLocalizations.of(context)!.createFailedToCreateConcept);
        }
        return;
      }

      // One green SnackBar: merge "you'll be notified" + "X cards left today"
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        final willNotify = _controller.selectedLanguages.isNotEmpty;
        final notifyText = willNotify
            ? l10n.createNotifyWhenCardReady
            : l10n.createCardAvailableInDictionarySoon;
        final remaining = result.cardsRemainingToday;
        final message = remaining != null
            ? '$notifyText ${l10n.createCardsRemainingToday(remaining.toString())}'
            : notifyText;
        AppSnackbar.showSuccess(context, message);
      }

      // Show warning message if any (e.g., image upload failed)
      if (result.warningMessage != null && mounted) {
        AppSnackbar.showWarning(context, result.warningMessage!);
      }
      
      // If no languages selected, open drawer immediately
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
            onEdit: (item, onEditDoneWithoutRegen) => _handleDrawerEdit(item, onEditDoneWithoutRegen),
            onDelete: _handleDrawerDelete,
          );
        }
      }
      // If languages are selected, drawer will open via callback when lemmas are done
      
      // Clear form after successful creation
      _termController.clear();
      _controller.clearForm();
    }
  }

  static const double _wideBreakpoint = 1024;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, child) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= _wideBreakpoint;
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
                      CreateConceptFormCard(
                        controller: _controller,
                        termController: _termController,
                        descriptionController: _descriptionController,
                        attributionController: _attributionController,
                        termFocusNode: _termFocusNode,
                        imageKey: _tutorialImageKey,
                        topicsKey: _tutorialTopicsKey,
                        captionKey: _tutorialCaptionKey,
                        createButtonKey: _tutorialCreateButtonKey,
                        isWide: isWide,
                        onCreate: _handleCreateConcept,
                        onAddTopicPressed: () {
                          final auth = Provider.of<AuthProvider>(context, listen: false);
                          showCreateTopicDialog(
                            context,
                            isSubscriber: auth.currentUser?.isSubscriber ?? false,
                            onOpenMembershipDrawer: () {
                              Navigator.of(context).pop();
                              showMembershipComparisonDrawer(context);
                            },
                          );
                        },
                      ),
                      if (!isWide) ...[
                        const SizedBox(height: 16),
                        RepaintBoundary(
                          key: _tutorialCreateButtonKey,
                          child: _buildNarrowCreateButton(context),
                        ),
                        _buildLanguagesMessageBelowCard(context),
                      ],
                      if (!_controller.isLoggedIn) ...[
                        const SizedBox(height: 16),
                        Center(
                          child: LoginPromptBanner(
                            message: AppLocalizations.of(context)!.createLoggedOutCaption,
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

  Widget _buildNarrowCreateButton(BuildContext context) {
    const buttonHeight = 48.0;
    return SizedBox(
      width: double.infinity,
      height: buttonHeight,
      child: ElevatedButton(
        onPressed: (_controller.isCreatingConcept || !_controller.isLoggedIn)
            ? null
            : _handleCreateConcept,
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
                AppLocalizations.of(context)!.createCardButton,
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

