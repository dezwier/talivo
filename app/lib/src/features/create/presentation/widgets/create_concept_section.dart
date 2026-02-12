import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:io';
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
  final _termController = TextEditingController();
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
    final result = await showDialog<EditResult>(
      context: context,
      builder: (context) => EditConceptScreen(item: item),
    );
    if (result?.success != true || !mounted) return;
    if (result!.phraseChanged) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You\'ll be notified when the card is updated.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Changes saved.'),
            behavior: SnackBarBehavior.floating,
            duration: Duration(seconds: 2),
          ),
        );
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Concept deleted successfully')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to delete concept: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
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
            payload: {'conceptId': conceptId, 'conceptTerm': conceptTerm},
          );
        }
      };

      final result = await _controller.createConcept();

      if (!result.success) {
        _controller.onLemmaGenerationComplete = null;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result.message ?? 'Failed to create concept'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // One green SnackBar: merge "you'll be notified" + "X cards left today"
      if (mounted) {
        final willNotify = _controller.selectedLanguages.isNotEmpty;
        final notifyText = willNotify
            ? 'You\'ll be notified when your card is ready.'
            : 'Your card will be available in the dictionary soon.';
        final remaining = result.cardsRemainingToday;
        final message = remaining != null
            ? '$notifyText You can create $remaining more cards today.'
            : notifyText;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: const Color(0xFF6B8E5A), // Pastel dark green (same as profile charts)
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.only(top: 48, right: 16, left: 16, bottom: 16),
            duration: const Duration(seconds: 3),
          ),
        );
      }

      // Show warning message if any (e.g., image upload failed)
      if (result.warningMessage != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.warningMessage!),
            backgroundColor: Colors.orange,
          ),
        );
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
    final topicWidgets = <Widget>[
      for (final topic in topics) _buildTopicButton(context, topic),
      _buildAddTopicButton(context),
    ];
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
    final text = parts.length == 1
        ? 'This card will be created in ${parts.first}.\nUpdate your languages in Profile > Settings.'
        : 'This card will be created in ${parts.join(' and ')}.\nUpdate your languages in Profile > Settings.';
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

  Widget _buildCreateCard(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 0.0),
      decoration: BoxDecoration(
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
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Create a card',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Add an image, optional topics and a caption',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 12),
            // Image on left, topics on right
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ImageSelectorWidget(
                    initialImage: _controller.selectedImage,
                    onImageChanged: (File? image) {
                      _controller.setSelectedImage(image);
                    },
                    term: _controller.term,
                    description: null,
                    topicDescription: _controller.selectedTopics.isNotEmpty
                        ? _controller.selectedTopics.first.description
                        : null,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTopicButtons(context),
                    ],
                  ),
                ),
              ],
            ),
            // Caption below image row
            const SizedBox(height: 16),
            TextFormField(
              controller: _termController,
              focusNode: _termFocusNode,
              autofocus: false,
              enabled: true,
              textCapitalization: TextCapitalization.sentences,
              onTap: () {
                _termFocusNode.canRequestFocus = true;
                _termFocusNode.requestFocus();
              },
              decoration: InputDecoration(
                labelText: 'Caption',
                hintText: 'Enter a phrase in any language',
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
                  return 'Please enter a caption';
                }
                return null;
              },
            ),
            // Advanced: description and attribution (subtle expandable)
            const SizedBox(height: 8),
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(top: 0, bottom: 4),
                title: Text(
                  'Advanced',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                children: [
                  TextFormField(
                    controller: _descriptionController,
                    decoration: InputDecoration(
                      labelText: 'Description',
                      hintText: 'Optional concept description',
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
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _attributionController,
                    decoration: InputDecoration(
                      labelText: 'Attribution',
                      hintText: 'e.g. photo credit',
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
                  ),
                ],
              ),
            ),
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
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildCreateCard(context),
                      const SizedBox(height: 16),

                      // Create Concept button
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWideScreen = constraints.maxWidth >= 1024;
                          if (isWideScreen) {
                            // Match the width of one card (half width minus gap)
                            return Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: (_controller.isCreatingConcept || !_controller.isLoggedIn) ? null : _handleCreateConcept,
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 10,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    child: _controller.isCreatingConcept
                                        ? const SizedBox(
                                            height: 16,
                                            width: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                            ),
                                          )
                                        : Text(
                                            'Create Concept',
                                            style: TextStyle(
                                              fontSize: AppTypography.scaleFontSize(14),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 16),
                                const Expanded(child: SizedBox()),
                              ],
                            );
                          } else {
                            return SizedBox(
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: (_controller.isCreatingConcept || !_controller.isLoggedIn) ? null : _handleCreateConcept,
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                    vertical: 14,
                                  ),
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
                                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                        ),
                                      )
                                    : Text(
                                        'Create Card',
                                        style: TextStyle(
                                          fontSize: AppTypography.scaleFontSize(16),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                              ),
                            );
                          }
                        },
                      ),
                      _buildLanguagesMessage(context),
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
