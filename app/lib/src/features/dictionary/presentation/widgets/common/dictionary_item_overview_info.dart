import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

/// Compact concept info for dictionary overview: topic icons and attribution/date.
class DictionaryItemOverviewConceptInfo extends StatelessWidget {
  final PairedDictionaryItem item;

  const DictionaryItemOverviewConceptInfo({
    super.key,
    required this.item,
  });

  @override
  Widget build(BuildContext context) {
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // First line: attribution (or date if missing)
        if ((item.conceptAttribution != null &&
                item.conceptAttribution!.trim().isNotEmpty) ||
            item.photoCreatedAt != null) ...[
          const SizedBox(height: 4),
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
        // Second line: topic icons
        if (item.topics.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.start,
            children: item.topics.map<Widget>((topic) {
              final icon =
                  topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                      ? topic['icon'] as String
                      : '📁';
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  icon,
                  style: TextStyle(
                    fontSize: AppTypography.scaleFontSize(16),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
