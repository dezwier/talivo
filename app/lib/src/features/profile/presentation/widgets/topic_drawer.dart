import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/create/data/flashcard_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/edit_concept_screen.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_delete.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/constants/app_colors.dart';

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
  bool _isDeleting = false;
  bool _isSharing = false;
  Topic? _currentTopic; // Track current topic (may be updated)

  // Track retrieving state per item/language combination
  final Map<String, bool> _retrievingLemmas = {}; // Key: '${conceptId}_${languageCode}'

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

  String? _getCreatorImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    if (imageUrl.startsWith('file://')) return null;
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    }
    final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
    return '${ApiConfig.baseUrl}/$cleanUrl';
  }

  Widget _buildCreatorAvatar(BuildContext context) {
    final username = _currentTopic?.createdByUsername;
    final imageUrl = _getCreatorImageUrl(_currentTopic?.createdByImageUrl);
    return SizedBox(
      width: 20,
      height: 20,
      child: CircleAvatar(
        radius: 10,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
        child: imageUrl != null
            ? null
            : Text(
                username != null && username.isNotEmpty
                    ? username[0].toUpperCase()
                    : '?',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
              ),
      ),
    );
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
      // For public topics, use the topic creator's user_id to see their concepts
      // plus any public concepts in the topic
      // For private topics, show only user's cards
      final userId = _currentTopic!.visibility == 'public' 
          ? _currentTopic!.createdByUserId  // Public topics: show topic creator's concepts + public ones
          : widget.currentUser.id;  // Private topics: show only user's concepts
      
      final result = await DictionaryService.instance.getDictionary(
        userId: userId,
        page: loadMore ? _currentPage + 1 : 1,
        pageSize: _pageSize,
        sortBy: 'alphabetical',
        visibleLanguageCodes: _languagesToShow,
        topicIds: [_currentTopic!.id],
        includeWithoutTopic: false,
      );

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
    } catch (e) {
      setState(() {
        _errorMessage = 'Error loading dictionary items: ${e.toString()}';
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Future<void> _handleRegenerateLemma(PairedDictionaryItem item, String languageCode) async {
    final key = '${item.conceptId}_$languageCode';
    
    // Set loading state
    setState(() {
      _retrievingLemmas[key] = true;
    });

    try {
      // Get concept term and description
      final term = item.conceptTerm ?? item.sourceCard?.translation ?? '';
      final description = item.conceptDescription;

      if (term.isEmpty) {
        if (!mounted) return;
        setState(() {
          _retrievingLemmas[key] = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Concept term is missing'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final result = await FlashcardService.generateLemma(
        term: term,
        targetLanguage: languageCode,
        description: description,
        conceptId: item.conceptId,
      );

      if (!mounted) return;

      // Clear loading state
      setState(() {
        _retrievingLemmas[key] = false;
      });

      if (result['success'] == true) {
        // Refresh the dictionary items to get updated data
        await _loadDictionaryItems();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['message'] as String? ?? 'Failed to retrieve lemma',
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;

      // Clear loading state
      setState(() {
        _retrievingLemmas[key] = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error retrieving lemma: ${e.toString()}'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _handleItemUpdated(PairedDictionaryItem item) async {
    // Refresh the dictionary items to get updated item
    await _loadDictionaryItems();
  }

  Future<void> _handleEdit(PairedDictionaryItem item) async {
    // Show edit concept dialog
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => EditConceptScreen(item: item),
    );

    if (result == true && mounted) {
      // Refresh the dictionary items to show updated concept
      await _loadDictionaryItems();
    }
  }

  Future<void> _handleDelete(PairedDictionaryItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const DeleteDictionaryDialog(),
    );

    if (confirmed == true && mounted) {
      try {
        // Delete the item by calling the API
        await DictionaryService.instance.deleteConcept(
          conceptId: item.conceptId,
        );

        // Refresh the dictionary items
        await _loadDictionaryItems();
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Translation deleted successfully'),
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Failed to delete translation: ${e.toString()}',
              ),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
      }
    }
  }

  Future<void> _handleShareTap() async {
    if (_currentTopic == null) return;
    
    // Load users for sharing
    setState(() {
      _isSharing = true;
    });

    try {
      final usersResult = await UserService.getAllUsers();
      
      if (!mounted) return;
      
      if (usersResult['success'] != true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(usersResult['message'] as String? ?? 'Failed to load users'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        setState(() {
          _isSharing = false;
        });
        return;
      }

      final users = usersResult['users'] as List<UserWithStats>;
      // Filter out current user
      final otherUsers = users
          .where((u) => u.user.id != widget.currentUser.id)
          .toList();

      if (otherUsers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No other users available to share with'),
          ),
        );
        setState(() {
          _isSharing = false;
        });
        return;
      }

      // Show user selection dialog
      final selectedUser = await showDialog<UserWithStats>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Share Topic'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: otherUsers.length,
              itemBuilder: (context, index) {
                final userWithStats = otherUsers[index];
                return ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      userWithStats.user.username.isNotEmpty
                          ? userWithStats.user.username[0].toUpperCase()
                          : '?',
                    ),
                  ),
                  title: Text(userWithStats.user.username),
                  subtitle: userWithStats.user.email.isNotEmpty
                      ? Text(userWithStats.user.email)
                      : null,
                  onTap: () {
                    Navigator.of(dialogContext).pop(userWithStats);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );

      if (selectedUser != null && mounted) {
        final currentTopic = _currentTopic;
        if (currentTopic == null) return;
        
        // Share topic with selected user
        final shareResult = await TopicService.shareTopic(
          currentTopic.id,
          targetUserId: selectedUser.user.id,
        );

        if (shareResult['success'] == true && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Topic shared with ${selectedUser.user.username}'),
              backgroundColor: Colors.green,
            ),
          );
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(shareResult['error'] as String? ?? 'Failed to share topic'),
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSharing = false;
        });
      }
    }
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
          // Delete button
          TextButton(
            onPressed: (_isUpdating || _isDeleting) ? null : () => _handleDeleteTopic(dialogContext),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: _isDeleting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                : const Text('Delete'),
          ),
          // Cancel button
          TextButton(
            onPressed: (_isUpdating || _isDeleting) ? null : () {
              Navigator.of(dialogContext).pop();
            },
            child: const Text('Cancel'),
          ),
          // Save button
          ElevatedButton(
            onPressed: (_isUpdating || _isDeleting) ? null : () => _handleUpdateTopic(dialogContext),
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

  Future<void> _handleDeleteTopic(BuildContext dialogContext) async {
    // Confirm deletion
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Topic'),
        content: const Text('Are you sure you want to delete this topic? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    if (_currentTopic == null) {
      return;
    }

    setState(() {
      _isDeleting = true;
    });

    final result = await TopicService.deleteTopic(_currentTopic!.id);

    setState(() {
      _isDeleting = false;
    });

    if (result['success'] == true) {
      // Refresh topics provider
      final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
      await topicsProvider.refresh();
      
      // Close both dialogs and the drawer
      Navigator.of(dialogContext).pop();
      if (mounted) {
        Navigator.of(context).pop();
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Topic deleted successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } else {
      final errorMessage = result['error'] as String? ?? 'Failed to delete topic';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
        ),
      );
    }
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
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Icon, title + count, avatar, follow/share count, public/private icon, cog & share on right
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      _currentTopic!.icon ?? '📚',
                      style: const TextStyle(fontSize: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              _toTitleCase(_currentTopic!.name),
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _totalItems.toString(),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.5),
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildCreatorAvatar(context),
                    const SizedBox(width: 8),
                    if (_currentTopic!.visibility == 'public') ...[
                      Icon(
                        Icons.people_outline,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _currentTopic!.subscribedCount.toString(),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                            ),
                      ),
                    ] else ...[
                      Icon(
                        Icons.share_outlined,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _currentTopic!.sharedCount.toString(),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                            ),
                      ),
                    ],
                    const SizedBox(width: 8),
                    Icon(
                      _currentTopic!.visibility == 'public'
                          ? Icons.public
                          : Icons.lock_outline,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                    if (_currentTopic!.visibility == 'private' &&
                        _currentTopic!.createdByUserId == widget.currentUser.id) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.share, size: 18),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: _isSharing ? null : _handleShareTap,
                        tooltip: 'Share topic',
                      ),
                    ],
                    if (_currentTopic!.createdByUserId == widget.currentUser.id) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        icon: const Icon(Icons.settings, size: 18),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: _handleSettingsTap,
                        tooltip: 'Topic settings',
                      ),
                    ],
                  ],
                ),
                // Description below both (icon and title), aligned to the left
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
        // Build retrieving state map for this item
        final retrievingMap = <String, bool>{};
        for (final langCode in _languagesToShow) {
          final key = '${item.conceptId}_$langCode';
          retrievingMap[langCode] = _retrievingLemmas[key] ?? false;
        }
        return DictionaryItemWidget(
          item: item,
          sourceLanguageCode: widget.currentUser.langNative,
          targetLanguageCode: widget.currentUser.langLearning,
          languageVisibility: _languageVisibility,
          languagesToShow: _languagesToShow,
          showDescription: true,
          showExtraInfo: true,
          showImage: true,
          showConceptInfo: true,
          showActionButtons: true,
          allItems: _items,
          onTap: null, // No longer opening drawer directly
          onEdit: () => _handleEdit(item),
          onDelete: () => _handleDelete(item),
          onRegenerate: (languageCode) => _handleRegenerateLemma(item, languageCode),
          onItemUpdated: (updatedItem) => _handleItemUpdated(updatedItem),
          isRetrieving: retrievingMap,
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

