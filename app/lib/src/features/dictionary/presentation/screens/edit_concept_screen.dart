import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';

/// Result of saving the edit dialog. [phraseChanged] is true when the concept term was changed.
class EditResult {
  final bool success;
  final bool phraseChanged;

  const EditResult({required this.success, required this.phraseChanged});
}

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

  int? _remainingToday;
  int? _dailyLimit;
  bool _quotaLoading = false;
  bool _quotaLoadedForPhraseChange = false;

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
        _remainingToday = data['remaining_today'] as int? ?? data['remainingToday'] as int?;
        _dailyLimit = data['limit'] as int? ?? data['dailyLimit'] as int?;
      }
    });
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

  Future<void> _pickPhotoDateTime() async {
    final initial = _controller.photoCreatedAt ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted) return;
    _controller.setPhotoCreatedAt(DateTime(
      date.year,
      date.month,
      date.day,
      time?.hour ?? 0,
      time?.minute ?? 0,
    ));
  }

  Widget _buildPhotoDateTimeField(BuildContext context) {
    final photoCreatedAt = _controller.photoCreatedAt;
    final formatter = DateFormat.yMd().add_Hm();
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _controller.isLoading ? null : _pickPhotoDateTime,
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(
              photoCreatedAt != null
                  ? formatter.format(photoCreatedAt)
                  : 'Set photo date & time',
            ),
          ),
        ),
        if (photoCreatedAt != null) ...[
          const SizedBox(width: 8),
          IconButton(
            onPressed: _controller.isLoading ? null : _controller.clearPhotoCreatedAt,
            icon: const Icon(Icons.clear),
            tooltip: 'Clear',
          ),
        ],
      ],
    );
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
    final originalTerm = (widget.item.conceptTerm ?? '').trim();
    final newTerm = _controller.termController.text.trim();
    final phraseChanged = newTerm != originalTerm;

    final success = await _controller.updateConcept();

    if (!mounted) return;

    if (success) {
      Navigator.of(context).pop(EditResult(success: true, phraseChanged: phraseChanged));
    } else {
      // Error message is already shown in the dialog
      // No need to close the dialog on error
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Edit Concept',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(const EditResult(success: false, phraseChanged: false)),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // Content
            Flexible(
              child: ListenableBuilder(
                listenable: _controller,
                builder: (context, _) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Term field (caption)
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller.termController,
                          builder: (context, value, _) {
                            const maxTerm = 200;
                            final len = value.text.length;
                            return TextField(
                              controller: _controller.termController,
                              maxLength: maxTerm,
                              decoration: InputDecoration(
                                labelText: 'Term',
                                hintText: 'Enter concept term',
                                border: const OutlineInputBorder(),
                                counterText: len >= maxTerm ? '$len / $maxTerm' : '',
                              ),
                              enabled: !_controller.isLoading,
                            );
                          },
                        ),
                        // Phrase-changed quota info (only when term differs from original)
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller.termController,
                          builder: (context, value, _) {
                            final phraseChanged = value.text.trim() != (widget.item.conceptTerm ?? '').trim();
                            if (!phraseChanged) return const SizedBox.shrink();
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && !_quotaLoading && !_quotaLoadedForPhraseChange) {
                                _loadQuotaForPhraseChange();
                              }
                            });
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: _remainingToday != null && _remainingToday! <= 0
                                        ? Theme.of(context).colorScheme.errorContainer
                                        : Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        _remainingToday != null && _remainingToday! <= 0
                                            ? Icons.warning_amber_rounded
                                            : Icons.info_outline,
                                        size: 20,
                                        color: _remainingToday != null && _remainingToday! <= 0
                                            ? Theme.of(context).colorScheme.onErrorContainer
                                            : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _quotaLoading
                                            ? Text(
                                                'Checking quota…',
                                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                                ),
                                              )
                                            : _remainingToday != null && _remainingToday! <= 0
                                                ? Text(
                                                    'You have no cards left today. Changing the phrase would generate new lemmas but your daily limit is reached. Try again tomorrow.',
                                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                      color: Theme.of(context).colorScheme.onErrorContainer,
                                                    ),
                                                  )
                                                : _remainingToday != null
                                                    ? Text(
                                                        'Proceeding with this edit will generate new lemmas and use 1 of your daily limit. You have $_remainingToday${_dailyLimit != null ? ' of $_dailyLimit' : ''} left today.',
                                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                                                        ),
                                                      )
                                                    : const SizedBox.shrink(),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        
                        // Description field
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller.descriptionController,
                          builder: (context, value, _) {
                            const maxDescription = 500;
                            final len = value.text.length;
                            return TextField(
                              controller: _controller.descriptionController,
                              maxLength: maxDescription,
                              decoration: InputDecoration(
                                labelText: 'Description',
                                hintText: 'Enter concept description',
                                border: const OutlineInputBorder(),
                                counterText: len >= maxDescription ? '$len / $maxDescription' : '',
                              ),
                              maxLines: 5,
                              enabled: !_controller.isLoading,
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        // Attribution field
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller.attributionController,
                          builder: (context, value, _) {
                            const maxAttribution = 200;
                            final len = value.text.length;
                            return TextField(
                              controller: _controller.attributionController,
                              maxLength: maxAttribution,
                              decoration: InputDecoration(
                                labelText: 'Attribution',
                                hintText: 'e.g. photo credit',
                                border: const OutlineInputBorder(),
                                counterText: len >= maxAttribution ? '$len / $maxAttribution' : '',
                              ),
                              maxLines: 2,
                              enabled: !_controller.isLoading,
                            );
                          },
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
                        const SizedBox(height: 16),
                        // Photo date/time
                        Text(
                          'Photo date & time',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildPhotoDateTimeField(context),
                        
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
            ),
            // Footer with save button
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller.termController,
                builder: (context, termValue, _) {
                  final phraseChanged = termValue.text.trim() != (widget.item.conceptTerm ?? '').trim();
                  final saveDisabled = phraseChanged &&
                      _remainingToday != null &&
                      _remainingToday! <= 0;
                  return ListenableBuilder(
                    listenable: _controller,
                    builder: (context, _) {
                      if (_controller.isLoading) {
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(const EditResult(success: false, phraseChanged: false)),
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16.0),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          ],
                        );
                      }
                      return Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(const EditResult(success: false, phraseChanged: false)),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: saveDisabled ? null : _handleSave,
                            child: const Text('Save'),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

