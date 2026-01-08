import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_query_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';

class TopicDrawer extends StatefulWidget {
  final Topic topic;
  final User currentUser;

  const TopicDrawer({
    super.key,
    required this.topic,
    required this.currentUser,
  });

  @override
  State<TopicDrawer> createState() => _TopicDrawerState();
}

class _TopicDrawerState extends State<TopicDrawer> {
  List<PairedDictionaryItem> _items = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;
  int _currentPage = 1;
  bool _hasNextPage = false;
  int _totalItems = 0; // Total count of items for this topic
  static const int _pageSize = 20;

  // Language visibility setup
  Map<String, bool> _languageVisibility = {};
  List<String> _languagesToShow = [];

  // Topic editing state
  final _editTitleController = TextEditingController();
  final _editDescriptionController = TextEditingController();
  final _editIconController = TextEditingController();
  String? _editVisibility;
  bool _isUpdating = false;
  Topic? _currentTopic; // Track current topic (may be updated)

  @override
  void initState() {
    super.initState();
    _currentTopic = widget.topic;
    _setupLanguages();
    _loadDictionaryItems();
  }

  @override
  void dispose() {
    _editTitleController.dispose();
    _editDescriptionController.dispose();
    _editIconController.dispose();
    super.dispose();
  }

  /// Convert string to title case
  String _toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text
        .split(' ')
        .map((word) => word.isEmpty
            ? word
            : word[0].toUpperCase() + word.substring(1).toLowerCase())
        .join(' ');
  }

  void _setupLanguages() {
    // Set up language visibility based on user's native and learning languages
    final nativeLang = widget.currentUser.langNative;
    final learningLang = widget.currentUser.langLearning;

    _languagesToShow = [];
    if (nativeLang.isNotEmpty) {
      _languagesToShow.add(nativeLang);
      _languageVisibility[nativeLang] = true;
    }
    if (learningLang != null && learningLang.isNotEmpty && learningLang != nativeLang) {
      _languagesToShow.add(learningLang);
      _languageVisibility[learningLang] = true;
    }

    // If no languages set, default to English
    if (_languagesToShow.isEmpty) {
      _languagesToShow = ['en'];
      _languageVisibility['en'] = true;
    }
  }

  Future<void> _loadDictionaryItems({bool loadMore = false}) async {
    if (loadMore && !_hasNextPage) return;
    if (loadMore && _isLoadingMore) return;

    setState(() {
      if (loadMore) {
        _isLoadingMore = true;
      } else {
        _isLoading = true;
        _currentPage = 1;
        _items = [];
      }
      _errorMessage = null;
    });

    try {
      final result = await DictionaryQueryService.getDictionary(
        userId: widget.currentUser.id,
        page: loadMore ? _currentPage + 1 : 1,
        pageSize: _pageSize,
        sortBy: 'alphabetical',
        visibleLanguageCodes: _languagesToShow,
        includeLemmas: false, // Topics only apply to phrases, not lemmas
        includePhrases: true,
        topicIds: [_currentTopic!.id],
        includeWithoutTopic: false,
      );

      if (result['success'] == true) {
        final List<dynamic> itemsData = result['items'] as List<dynamic>;
        final newItems = itemsData
            .map((json) => PairedDictionaryItem.fromJson(json as Map<String, dynamic>))
            .toList();

        setState(() {
          if (loadMore) {
            _items.addAll(newItems);
            _currentPage++;
          } else {
            _items = newItems;
            _currentPage = 1;
            _totalItems = result['total'] as int? ?? 0;
          }
          _hasNextPage = result['has_next'] as bool? ?? false;
          _isLoading = false;
          _isLoadingMore = false;
        });
      } else {
        setState(() {
          _errorMessage = result['message'] as String? ?? 'Failed to load dictionary items';
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error loading dictionary items: ${e.toString()}';
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  void _handleItemTap(PairedDictionaryItem item) {
    // Open concept drawer - reuse existing functionality
    showConceptDrawer(
      context,
      conceptId: item.conceptId,
      languageVisibility: _languageVisibility,
      languagesToShow: _languagesToShow,
      userId: widget.currentUser.id,
      onItemUpdated: () {
        // Refresh the topic drawer when an item is updated
        _loadDictionaryItems();
      },
    );
  }

  void _handleSettingsTap() {
    _editTitleController.text = _currentTopic!.name;
    _editDescriptionController.text = _currentTopic!.description ?? '';
    _editIconController.text = _currentTopic!.icon ?? '';
    _editVisibility = _currentTopic!.visibility;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit Topic'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Name field
              TextField(
                controller: _editTitleController,
                decoration: InputDecoration(
                  labelText: 'Title',
                  hintText: 'Enter topic title',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              // Icon field
              TextField(
                controller: _editIconController,
                decoration: InputDecoration(
                  labelText: 'Icon',
                  hintText: 'Enter a single emoji',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
              ),
              const SizedBox(height: 12),
              // Description field
              TextField(
                controller: _editDescriptionController,
                decoration: InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'Enter topic description',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                textCapitalization: TextCapitalization.sentences,
                minLines: 2,
                maxLines: 4,
              ),
              const SizedBox(height: 12),
              // Visibility selector
              DropdownButtonFormField<String>(
                value: _editVisibility,
                decoration: InputDecoration(
                  labelText: 'Visibility',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'private',
                    child: Text('Private'),
                  ),
                  DropdownMenuItem(
                    value: 'public',
                    child: Text('Public'),
                  ),
                ],
                onChanged: (value) {
                  setState(() {
                    _editVisibility = value;
                  });
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isUpdating ? null : () {
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: _isUpdating ? null : () => _handleUpdateTopic(dialogContext),
            child: _isUpdating
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleUpdateTopic(BuildContext dialogContext) async {
    final title = _editTitleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a title'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_currentTopic == null) {
      return;
    }

    setState(() {
      _isUpdating = true;
    });

    final result = await TopicService.updateTopic(
      _currentTopic!.id,
      name: title,
      description: _editDescriptionController.text.trim().isNotEmpty
          ? _editDescriptionController.text.trim()
          : null,
      icon: _editIconController.text.trim().isNotEmpty
          ? _editIconController.text.trim()
          : null,
      visibility: _editVisibility,
    );

    setState(() {
      _isUpdating = false;
    });

    if (result['success'] == true) {
      final updatedTopic = result['topic'] as Topic;
      setState(() {
        _currentTopic = updatedTopic;
      });
      
      // Refresh topics provider
      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();
      
      Navigator.of(dialogContext).pop();
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Topic updated successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } else {
      final errorMessage = result['error'] as String? ?? 'Failed to update topic';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
            child: Row(
              children: [
                // Icon
                if (_currentTopic!.icon != null)
                  Text(
                    _currentTopic!.icon!,
                    style: const TextStyle(fontSize: 24),
                  )
                else
                  const Icon(Icons.topic, size: 24),
                const SizedBox(width: 12),
                // Name and info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title with inline public/private icon
                      Row(
                        children: [
                          // Public/Private icon (inline with title)
                          Icon(
                            _currentTopic!.visibility == 'public'
                                ? Icons.public
                                : Icons.lock_outline,
                            size: 16,
                            color: _currentTopic!.visibility == 'public'
                                ? Colors.green.shade600
                                : Colors.grey.shade600,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _toTitleCase(_currentTopic!.name),
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      // Stats row (cards and likes)
                      Row(
                        children: [
                          // Card count
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                '📚',
                                style: TextStyle(fontSize: 12),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _totalItems.toString(),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontSize: 12,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          // Likes
                          if (_currentTopic!.liked > 0)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  '❤️',
                                  style: TextStyle(fontSize: 12),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _currentTopic!.liked.toString(),
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        fontSize: 12,
                                      ),
                                ),
                              ],
                            ),
                        ],
                      ),
                      // Description
                      if (_currentTopic!.description != null && _currentTopic!.description!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          _currentTopic!.description!,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Settings button
                IconButton(
                  icon: const Icon(Icons.settings),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: _handleSettingsTap,
                  tooltip: 'Topic settings',
                ),
                // Close button
                IconButton(
                  icon: const Icon(Icons.close),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 24),
          // Content
          Flexible(
            child: _buildContent(),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_isLoading && _items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_errorMessage != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Error loading items',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => _loadDictionaryItems(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 16),
              Text(
                'No items in this topic',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Add phrases to this topic to see them here',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      itemCount: _items.length + (_hasNextPage ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          // Loading more indicator
          if (_isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            );
          }
          // Load more trigger
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _loadDictionaryItems(loadMore: true);
          });
          return const SizedBox.shrink();
        }

        final item = _items[index];
        return DictionaryItemWidget(
          item: item,
          sourceLanguageCode: widget.currentUser.langNative,
          targetLanguageCode: widget.currentUser.langLearning,
          languageVisibility: _languageVisibility,
          languagesToShow: _languagesToShow,
          showDescription: true,
          showExtraInfo: true,
          allItems: _items,
          onTap: () => _handleItemTap(item),
        );
      },
    );
  }
}

/// Helper function to show topic drawer
void showTopicDrawer({
  required BuildContext context,
  required Topic topic,
  required User currentUser,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => TopicDrawer(
      topic: topic,
      currentUser: currentUser,
    ),
  );
}

