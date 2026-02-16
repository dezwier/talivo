import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/task_notification_store.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'image_selector_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/utils/language_emoji.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';

class CreateConceptSection extends StatefulWidget {
  const CreateConceptSection({
    super.key,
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

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final languagesProvider = Provider.of<LanguagesProvider>(context, listen: false);
    _controller = CreateConceptController(authProvider, topicsProvider, languagesProvider);
    
    // Defer initialization to avoid calling notifyListeners() during build
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _controller.initialize();
    });
    
    // Listen to auth provider changes to refresh topics
    authProvider.addListener(_onAuthChanged);
    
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
        store.addCompleted(
          HeavyTaskType.cardEdited,
          payload: {'conceptId': item.conceptId, 'conceptTerm': item.conceptTerm ?? ''},
        );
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
    final overlay = Overlay.of(context);
    final step = _tutorialStep;
    final l10n = AppLocalizations.of(context)!;
    final messages = [
      l10n.createTutorialIntro,
      l10n.createTutorialImage,
      l10n.createTutorialCaption,
      l10n.createTutorialTopics,
      l10n.createTutorialButton,
    ];
    final keys = [_tutorialImageKey, _tutorialCaptionKey, _tutorialTopicsKey, _tutorialCreateButtonKey];
    final isIntroStep = step == 0;
    if (!isIntroStep && step > keys.length) return;
    final key = isIntroStep ? null : keys[step - 1];
    final message = messages[step];
    final isLast = step == messages.length - 1;

    _tutorialOverlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final size = MediaQuery.sizeOf(overlayContext);
        Rect? highlightRect;
        double? tooltipTop;
        double? tooltipBottom;
        double? tooltipLeft;
        double? tooltipRight;
        if (isIntroStep) {
          tooltipTop = 48.0;
          tooltipLeft = 24.0;
          tooltipRight = 24.0;
        } else {
          final box = key!.currentContext?.findRenderObject() as RenderBox?;
          Rect? targetRect;
          if (box != null && box.hasSize) {
            targetRect = box.localToGlobal(Offset.zero) & box.size;
          }
          highlightRect = targetRect?.inflate(8);
          if (highlightRect != null) {
            const topMargin = 16.0;
            const bottomMargin = 24.0;
            const maxTooltipHeight = 320.0;
            final rect = highlightRect!;
            final bottomLimit = size.height - bottomMargin;
            final preferredBelow = rect.bottom + 12;
            if (preferredBelow + maxTooltipHeight <= bottomLimit) {
              tooltipTop = preferredBelow.clamp(topMargin, bottomLimit - maxTooltipHeight);
            } else if (rect.top - 12 - maxTooltipHeight >= topMargin) {
              tooltipBottom = size.height - (rect.top - 12);
            } else {
              tooltipTop = (rect.bottom - maxTooltipHeight).clamp(topMargin, bottomLimit - maxTooltipHeight);
            }
            tooltipLeft = rect.left.clamp(16.0, size.width - 280);
          }
        }
        final introParts = isIntroStep && message.contains('\n\n')
            ? message.split('\n\n')
            : null;
        return SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (isLast) {
                      _removeTutorialOverlay();
                    } else {
                      setState(() {
                        _tutorialStep++;
                        _showTutorialStep();
                      });
                    }
                  },
                ),
              ),
              if (!isIntroStep && highlightRect != null)
                IgnorePointer(
                  child: CustomPaint(
                    size: size,
                    painter: _TutorialBarrierPainter(
                      barrierColor: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.2),
                      highlightRect: highlightRect!,
                      highlightRadius: 8,
                    ),
                  ),
                ),
              if (isIntroStep)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.2),
                    ),
                  ),
                ),
              if (isIntroStep || tooltipTop != null || tooltipBottom != null)
                Positioned(
                  left: tooltipLeft ?? 16.0,
                  top: tooltipBottom == null ? tooltipTop : null,
                  bottom: tooltipBottom,
                  right: tooltipRight,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: tooltipRight != null ? size.width - 48 : 280),
                    child: Material(
                      elevation: 8,
                      borderRadius: BorderRadius.circular(12),
                      color: Theme.of(overlayContext).colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (introParts != null && introParts.length >= 2) ...[
                              Text(
                                introParts[0],
                                style: Theme.of(overlayContext).textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                introParts.sublist(1).join('\n\n'),
                                style: Theme.of(overlayContext).textTheme.bodyMedium,
                              ),
                            ] else
                              Text(
                                message,
                                style: Theme.of(overlayContext).textTheme.bodyMedium,
                              ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (step > 0)
                                  TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _tutorialStep--;
                                        _showTutorialStep();
                                      });
                                    },
                                    child: Text(l10n.commonTutorialPrevious),
                                  ),
                                if (step > 0) const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () {
                                    if (isLast) {
                                      _removeTutorialOverlay();
                                    } else {
                                      setState(() {
                                        _tutorialStep++;
                                        _showTutorialStep();
                                      });
                                    }
                                  },
                                  child: Text(isLast ? l10n.commonTutorialDone : l10n.commonTutorialNext),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  @override
  void dispose() {
    _removeTutorialOverlay();
    _controller.removeListener(_onControllerChanged);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    authProvider.removeListener(_onAuthChanged);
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

  static const double _topicButtonSize = 30;
  static const double _topicButtonGap = 8;

  static const int _topicButtonsPerRow = 4;
  static const double _widePlaceholderSize = 450;
  static const double _wideBreakpoint = 1024;

  Widget _buildTopicButtons(BuildContext context, {bool singleRow = false}) {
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
    final topicWidgets = <Widget>[
      for (final topic in topics) _buildTopicButton(context, topic),
      _buildAddTopicButton(context),
    ];
    if (singleRow) {
      return Wrap(
        spacing: _topicButtonGap,
        runSpacing: _topicButtonGap,
        children: topicWidgets,
      );
    }
    final rows = <Widget>[];
    for (var i = 0; i < topicWidgets.length; i += _topicButtonsPerRow) {
      final rowChildren = topicWidgets
          .skip(i)
          .take(_topicButtonsPerRow)
          .toList();
      rows.add(
        Padding(
          padding: EdgeInsets.only(
            bottom: i + _topicButtonsPerRow < topicWidgets.length
                ? _topicButtonGap
                : 0,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var j = 0; j < rowChildren.length; j++) ...[
                if (j > 0) const SizedBox(width: _topicButtonGap),
                rowChildren[j],
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: rows,
    );
  }

  Widget _buildAddTopicButton(BuildContext context) {
    return SizedBox(
      width: _topicButtonSize,
      height: _topicButtonSize,
      child: OutlinedButton(
        onPressed: () {
          showCreateTopicDialog(context);
          // Dialog refreshes TopicsProvider on success; controller listens to it
          // so topic icons will rebuild when new topic is added
        },
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(_topicButtonSize, _topicButtonSize),
          side: BorderSide(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
          backgroundColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: Icon(
          Icons.add,
          size: AppTypography.scaleFontSize(20),
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ),
      ),
    );
  }

  Widget _buildTopicButton(BuildContext context, Topic topic) {
    final isSelected = _controller.selectedTopics.any((t) => t.id == topic.id);

    return SizedBox(
      width: _topicButtonSize,
      height: _topicButtonSize,
      child: OutlinedButton(
        onPressed: () {
          _controller.setSelectedTopic(topic);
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
          topic.icon != null && topic.icon!.isNotEmpty
              ? topic.icon!
              : '📁',
          style: TextStyle(fontSize: AppTypography.scaleFontSize(20), height: 1.0),
        ),
      ),
    );
  }

  String _languageDisplayName(String code) {
    for (final lang in _controller.languages) {
      if (lang.code == code) return lang.name;
    }
    return code;
  }

  Widget _buildLanguagesMessage(BuildContext context) {
    final user = _controller.currentUser;
    if (user == null || _controller.selectedLanguages.isEmpty) {
      return const SizedBox.shrink();
    }
    final parts = <String>[];
    for (final code in _controller.selectedLanguages) {
      final flag = LanguageEmoji.getEmoji(code);
      final name = _languageDisplayName(code);
      parts.add('$flag $name');
    }
    if (parts.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final text = parts.length == 1
        ? l10n.createCardCreatedInSingle(parts.first)
        : l10n.createCardCreatedInMultiple(parts.join(' and '));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleRow(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.edit_outlined,
          size: 20,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 8),
        Text(
          AppLocalizations.of(context)!.createCardTitle,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        IconButton(
          icon: Icon(
            Icons.info_outline,
            size: 20,
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
          onPressed: _startCreateTutorial,
          style: IconButton.styleFrom(
            padding: const EdgeInsets.all(4),
            minimumSize: const Size(32, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          tooltip: AppLocalizations.of(context)!.createHowToCreateCard,
        ),
      ],
    );
  }

  Widget _buildImageSelector() {
    return ImageSelectorWidget(
      initialImage: _controller.selectedImage,
      onImageChanged: (image) {
        _controller.setSelectedImage(image);
      },
    );
  }

  static const int _maxCaption = 200;

  Widget _buildCaptionField(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _termController,
      builder: (context, value, _) {
        final len = value.text.length;
        return TextFormField(
          controller: _termController,
          focusNode: _termFocusNode,
          autofocus: false,
          enabled: true,
          textCapitalization: TextCapitalization.sentences,
          maxLength: _maxCaption,
          onTap: () {
            _termFocusNode.canRequestFocus = true;
            _termFocusNode.requestFocus();
          },
          decoration: InputDecoration(
            labelText: AppLocalizations.of(context)!.createCaptionLabel,
            hintText: AppLocalizations.of(context)!.createCaptionHint,
            counterText: len >= _maxCaption ? '$len / $_maxCaption' : '',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: Theme.of(context).brightness == Brightness.light
                    ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                    : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: Theme.of(context).brightness == Brightness.light
                    ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                    : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(
                color: Theme.of(context).colorScheme.primary,
                width: 2,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
          minLines: 1,
          maxLines: 8,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return AppLocalizations.of(context)!.createCaptionRequired;
            }
            return null;
          },
        );
      },
    );
  }

  static const int _maxDescription = 500;
  static const int _maxAttribution = 200;

  Widget _buildAdvancedOptions(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 0, bottom: 4),
        title: Text(
          AppLocalizations.of(context)!.createAdvancedLabel,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        children: [
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _descriptionController,
            builder: (context, value, _) {
              final len = value.text.length;
              return TextFormField(
                controller: _descriptionController,
                maxLength: _maxDescription,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.createDescriptionLabel,
                  hintText: AppLocalizations.of(context)!.createDescriptionHint,
                  counterText: len >= _maxDescription ? '$len / $_maxDescription' : '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: Theme.of(context).brightness == Brightness.light
                          ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                          : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: Theme.of(context).brightness == Brightness.light
                          ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                          : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                minLines: 1,
                maxLines: 3,
              );
            },
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _attributionController,
            builder: (context, value, _) {
              final len = value.text.length;
              return TextFormField(
                controller: _attributionController,
                maxLength: _maxAttribution,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context)!.createAttributionLabel,
                  hintText: AppLocalizations.of(context)!.createAttributionHint,
                  counterText: len >= _maxAttribution ? '$len / $_maxAttribution' : '',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: Theme.of(context).brightness == Brightness.light
                          ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                          : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: Theme.of(context).brightness == Brightness.light
                          ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
                          : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                      color: Theme.of(context).colorScheme.primary,
                      width: 2,
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                minLines: 1,
                maxLines: 2,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCreateButton(BuildContext context, {bool compact = false}) {
    const buttonHeight = 48.0; // Match lesson start button height
    return RepaintBoundary(
      key: _tutorialCreateButtonKey,
      child: SizedBox(
        width: compact ? null : double.infinity,
        height: buttonHeight,
        child: ElevatedButton(
        onPressed: (_controller.isCreatingConcept || !_controller.isLoggedIn) ? null : _handleCreateConcept,
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, buttonHeight),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 16 : 24,
            vertical: 0,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: _controller.isCreatingConcept
            ? SizedBox(
                height: compact ? 16 : 20,
                width: compact ? 16 : 20,
                child: const CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Text(
                compact ? AppLocalizations.of(context)!.createConceptButton : AppLocalizations.of(context)!.createCardButton,
                style: TextStyle(
                  fontSize: AppTypography.scaleFontSize(compact ? 14 : 16),
                  fontWeight: FontWeight.w600,
                ),
              ),
        ),
      ),
    );
  }

  Widget _buildCreateCard(BuildContext context, {required bool isWide}) {
    final decoration = BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        width: 1.0,
        style: BorderStyle.solid,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.05),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );

    if (isWide) {
      // Big screen: 200px placeholder left, right column = topics row, caption, advanced, button, smallprint
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 0.0),
        decoration: decoration,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RepaintBoundary(
                key: _tutorialImageKey,
                child: SizedBox(
                  width: _widePlaceholderSize,
                  height: _widePlaceholderSize,
                  child: _buildImageSelector(),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RepaintBoundary(
                      key: _tutorialTopicsKey,
                      child: _buildTopicButtons(context, singleRow: true),
                    ),
                    const SizedBox(height: 12),
                    RepaintBoundary(
                      key: _tutorialCaptionKey,
                      child: _buildCaptionField(context),
                    ),
                    const SizedBox(height: 8),
                    _buildAdvancedOptions(context),
                    const SizedBox(height: 16),
                    _buildCreateButton(context, compact: true),
                    _buildLanguagesMessage(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Narrow: stacked layout, button and smallprint below card
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 0.0),
      decoration: decoration,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: RepaintBoundary(
                    key: _tutorialImageKey,
                    child: _buildImageSelector(),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: RepaintBoundary(
                    key: _tutorialTopicsKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTopicButtons(context),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            RepaintBoundary(
              key: _tutorialCaptionKey,
              child: _buildCaptionField(context),
            ),
            const SizedBox(height: 8),
            _buildAdvancedOptions(context),
          ],
        ),
      ),
    );
  }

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
                _buildTitleRow(context),
                const SizedBox(height: 12),
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildCreateCard(context, isWide: isWide),
                      if (!isWide) ...[
                        const SizedBox(height: 16),
                        _buildCreateButton(context, compact: false),
                        _buildLanguagesMessage(context),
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
}

class _TutorialBarrierPainter extends CustomPainter {
  final Color barrierColor;
  final Rect highlightRect;
  final double highlightRadius;

  _TutorialBarrierPainter({
    required this.barrierColor,
    required this.highlightRect,
    required this.highlightRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final highlightPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(highlightRect, Radius.circular(highlightRadius)),
      );
    final path = Path.combine(PathOperation.difference, fullPath, highlightPath);
    canvas.drawPath(path, Paint()..color = barrierColor);
  }

  @override
  bool shouldRepaint(covariant _TutorialBarrierPainter oldDelegate) =>
      oldDelegate.highlightRect != highlightRect ||
      oldDelegate.barrierColor != barrierColor;
}
