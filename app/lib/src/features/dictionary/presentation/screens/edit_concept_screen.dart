import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/constants/app_typography.dart';

class EditConceptScreen extends StatefulWidget {
  final PairedDictionaryItem item;

  const EditConceptScreen({
    super.key,
    required this.item,
  });

  @override
  State<EditConceptScreen> createState() => _EditConceptScreenState();
}

class _EditConceptScreenState extends State<EditConceptScreen> {
  late EditConceptController _controller;

  @override
  void initState() {
    super.initState();
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    _controller = EditConceptController(item: widget.item, topicsProvider: topicsProvider);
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
      setState(() {});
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
    final int rowCount = (topics.length / itemsPerRow).ceil();

    return Column(
      children: [
        const SizedBox(height: 2),
        // Topic buttons in grid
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
    
    // If this index is beyond the topics list, show empty space
    if (index >= topics.length) {
      return const SizedBox.shrink();
    }
    
    // Show the topic button
    return _buildTopicButton(context, topics[index]);
  }

  Widget _buildTopicButton(BuildContext context, Topic topic) {
    final isSelected = _controller.selectedTopics.any((t) => t.id == topic.id);

    return SizedBox(
      height: 35,
      child: OutlinedButton(
        onPressed: () {
          _controller.toggleTopic(topic);
        },
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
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
            style: TextStyle(fontSize: AppTypography.scaleFontSize(20), height: 1.0),
          ),
        ),
      ),
    );
  }

  Future<void> _handleSave() async {
    final success = await _controller.updateConcept();
    
    if (!mounted) return;

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Concept updated successfully'),
        ),
      );
      Navigator.of(context).pop(true); // Return true to indicate success
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _controller.errorMessage ?? 'Failed to update concept',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Concept'),
        actions: [
          if (_controller.isLoading)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.check),
              onPressed: _handleSave,
              tooltip: 'Save',
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Term field
                TextField(
                  controller: _controller.termController,
                  decoration: const InputDecoration(
                    labelText: 'Term',
                    hintText: 'Enter concept term',
                    border: OutlineInputBorder(),
                  ),
                  enabled: !_controller.isLoading,
                ),
                const SizedBox(height: 16),
                
                // Description field
                TextField(
                  controller: _controller.descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    hintText: 'Enter concept description',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 5,
                  enabled: !_controller.isLoading,
                ),
                const SizedBox(height: 16),
                
                // Topic selection
                Text(
                  'Topic Islands',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 8),
                // Topic buttons in grid layout
                _buildTopicButtons(context),
                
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
            ),
          );
        },
      ),
    );
  }
}

