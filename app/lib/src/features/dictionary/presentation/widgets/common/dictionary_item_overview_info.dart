import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

/// Compact concept info for dictionary overview: topic icons and attribution/date.
class DictionaryItemOverviewConceptInfo extends StatelessWidget {
  final PairedDictionaryItem item;
  final ValueChanged<Map<String, dynamic>>? onTopicTap;

  const DictionaryItemOverviewConceptInfo({
    super.key,
    required this.item,
    this.onTopicTap,
  });

  @override
  Widget build(BuildContext context) {
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
    final hasMetaText = (item.conceptAttribution != null &&
            item.conceptAttribution!.trim().isNotEmpty) ||
        item.photoCreatedAt != null;
    final topicChips = item.topics.map<Widget>((topic) {
      final icon = topic['icon'] != null && (topic['icon'] as String).isNotEmpty
          ? topic['icon'] as String
          : '📁';
      final iconWidget = Text(
        icon,
        style: TextStyle(
          fontSize: AppTypography.scaleFontSize(16),
        ),
      );
      if (onTopicTap == null) return iconWidget;
      return InkWell(
        onTap: () => onTopicTap!(topic),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
          child: iconWidget,
        ),
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (topicChips.isNotEmpty || hasMetaText) ...[
          const SizedBox(height: 4),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              ...topicChips,
              if (topicChips.isNotEmpty && hasMetaText)
                Text(
                  '•',
                  style: mutedStyle,
                ),
              if (hasMetaText)
                Text(
                  (item.conceptAttribution != null &&
                          item.conceptAttribution!.trim().isNotEmpty)
                      ? item.conceptAttribution!.trim()
                      : DateFormat('dd-MM-yyyy').format(item.photoCreatedAt!),
                  style: mutedStyle,
                  textAlign: TextAlign.start,
                  maxLines: null,
                  overflow: TextOverflow.visible,
                  softWrap: true,
                ),
            ],
          ),
        ],
      ],
    );
  }
}
