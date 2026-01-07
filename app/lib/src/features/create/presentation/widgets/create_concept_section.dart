import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:io';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'image_selector_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/common_widgets/language_selection_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'drawers/topic_drawer.dart';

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
  }
  
  void _onAuthChanged() {
    // Reload topics when auth state changes
    _controller.loadTopics();
  }
  
  void _openTopicDrawer(BuildContext context) {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Create Topic',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return TopicDrawer(
          topics: _controller.topics,
          initialSelectedTopics: _controller.selectedTopics,
          userId: _controller.userId,
          onTopicsChanged: null, // Don't update selection from drawer - use buttons instead
          onTopicCreated: () async {
            await _controller.loadTopics();
          },
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(1.0, 0.0),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOut,
          )),
          child: child,
        );
      },
    );
  }

  @override
  void dispose() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    authProvider.removeListener(_onAuthChanged);
    _termController.dispose();
    _termFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleCreateConcept() async {
    if (_formKey.currentState!.validate()) {
      // Set up callback to open drawer when lemma generation completes
      _controller.onLemmaGenerationComplete = (int conceptId, Map<String, bool>? languageVisibility, List<String>? languagesToShow) {
        if (mounted) {
          showConceptDrawer(
            context,
            conceptId: conceptId,
            languageVisibility: languageVisibility,
            languagesToShow: languagesToShow,
          );
        }
      };
      
      final result = await _controller.createConcept();
      
      if (!result.success) {
        // Clear callback on error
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
      if (result.conceptId != null && _controller.selectedLanguages.isEmpty) {
        if (mounted) {
          showConceptDrawer(
            context,
            conceptId: result.conceptId!,
            languageVisibility: result.languageVisibility,
            languagesToShow: result.languagesToShow,
          );
        }
        // Clear callback since we already opened the drawer
        _controller.onLemmaGenerationComplete = null;
      }
      // If languages are selected, drawer will open via callback when lemmas are done
      
      // Clear form after successful creation
      _termController.clear();
      _controller.clearForm();
    }
  }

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
    const itemsPerRow = 4;
    // Total items including the + button
    final totalItems = topics.length + 1;
    final int rowCount = (totalItems / itemsPerRow).ceil();

    return Column(
      children: [
        const SizedBox(height: 2),
        // Topic buttons in grid with + button inline
        for (int row = 0; row < rowCount; row++)
          Padding(
            padding: EdgeInsets.only(bottom: row < rowCount - 1 ? 8 : 0),
            child: Row(
              children: [
                for (int col = 0; col < itemsPerRow; col++)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: col < itemsPerRow - 1 ? 8 : 8,
                      ),
                      child: _buildTopicItem(context, row, col, itemsPerRow, topics),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildTopicItem(BuildContext context, int row, int col, int itemsPerRow, List<Topic> topics) {
    final index = row * itemsPerRow + col;
    
    // If this is the last item (after all topics), show the + button
    if (index == topics.length) {
      return SizedBox(
        height: 35,
        child: OutlinedButton(
          onPressed: () => _openTopicDrawer(context),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
              width: 1,
            ),
            backgroundColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Center(
            child: Icon(
              Icons.add,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      );
    }
    
    // If this index is beyond the topics list, show empty space
    if (index > topics.length) {
      return const SizedBox.shrink();
    }
    
    // Otherwise, show the topic button
    return _buildTopicButton(context, topics[index]);
  }

  Widget _buildTopicButton(BuildContext context, Topic topic) {
    final isSelected = _controller.selectedTopics.any((t) => t.id == topic.id);

    return SizedBox(
      height: 35,
      child: OutlinedButton(
        onPressed: () {
          _controller.setSelectedTopic(topic);
        },
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          side: BorderSide(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: isSelected ? 1 : 1,
          ),
          backgroundColor: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: Center(
          child: Text(
            topic.icon != null && topic.icon!.isNotEmpty
                ? topic.icon!
                : '📁',
            style: TextStyle(fontSize: AppTypography.scaleFontSize(24), height: 1.0),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1(BuildContext context) {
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
              'Step 1: Choose image and caption',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Select an image and provide a caption for your concept',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Image selector on the left
                ImageSelectorWidget(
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
                const SizedBox(width: 16),
                // Caption textfield on the right
                Expanded(
                  child: TextFormField(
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
                      hintText: 'Enter a phrase describing the concept',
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
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStep2(BuildContext context) {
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
              'Step 2: Choose languages and topics',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Select the languages and topics the concept should be available in',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Languages on the left
                Expanded(
                  flex: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Languages',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      LanguageSelectionWidget(
                        languages: _controller.languages,
                        selectedLanguages: _controller.selectedLanguages,
                        isLoading: _controller.isLoadingLanguages,
                        onSelectionChanged: (List<String> selected) {
                          _controller.setSelectedLanguages(selected);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                // Topic islands on the right
                Expanded(
                  flex: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Topic Islands',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Topic buttons in grid layout
                      _buildTopicButtons(context),
                    ],
                  ),
                ),
              ],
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
            final isWideScreen = constraints.maxWidth >= 1024;
            
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isWideScreen)
                        // Wide screen: Step 1 and Step 2 side by side
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _buildStep1(context),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: _buildStep2(context),
                            ),
                          ],
                        )
                      else
                        // Small screen: Step 1 and Step 2 stacked
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildStep1(context),
                            const SizedBox(height: 16),
                            _buildStep2(context),
                          ],
                        ),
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
                                        'Create Concept',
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
