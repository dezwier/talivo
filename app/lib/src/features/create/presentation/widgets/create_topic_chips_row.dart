import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Shared topic selection row (chips + add button) for the create flow.
class CreateTopicChipsRow extends StatelessWidget {
  final CreateConceptController controller;
  final VoidCallback onAddTopicPressed;

  static const double _topicButtonSize = 30;
  static const double _topicButtonGap = 8;

  const CreateTopicChipsRow({
    super.key,
    required this.controller,
    required this.onAddTopicPressed,
  });

  @override
  Widget build(BuildContext context) {
    if (controller.isLoadingTopics) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
      );
    }
    final topics = controller.topics;
    final topicWidgets = <Widget>[
      for (final topic in topics) _buildTopicButton(context, topic),
      _buildAddTopicButton(context),
    ];
    return Wrap(
      spacing: _topicButtonGap,
      runSpacing: _topicButtonGap,
      children: topicWidgets,
    );
  }

  Widget _buildAddTopicButton(BuildContext context) {
    return SizedBox(
      width: _topicButtonSize,
      height: _topicButtonSize,
      child: OutlinedButton(
        onPressed: controller.isLoggedIn ? onAddTopicPressed : null,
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
    final isSelected =
        controller.selectedTopics.any((t) => t.id == topic.id);
    return SizedBox(
      width: _topicButtonSize,
      height: _topicButtonSize,
      child: OutlinedButton(
        onPressed: () => controller.setSelectedTopic(topic),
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
          topic.icon != null && topic.icon!.isNotEmpty ? topic.icon! : '📁',
          style: TextStyle(
              fontSize: AppTypography.scaleFontSize(20), height: 1.0),
        ),
      ),
    );
  }
}
