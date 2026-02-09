import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/constants/app_typography.dart';

class ConceptInfoWidget extends StatelessWidget {
  final PairedDictionaryItem item;

  const ConceptInfoWidget({
    super.key,
    required this.item,
  });

  static TextStyle _mutedStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall!.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
    );
  }

  static TextStyle _bodyStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall!.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
    );
  }

  @override
  Widget build(BuildContext context) {
    const spacing = SizedBox(height: 6);
    return Container(
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Attribution or date (instead of concept id)
          if ((item.conceptAttribution != null && item.conceptAttribution!.trim().isNotEmpty) ||
              item.photoCreatedAt != null) ...[
            Text(
              (item.conceptAttribution != null && item.conceptAttribution!.trim().isNotEmpty)
                  ? item.conceptAttribution!.trim()
                  : DateFormat('dd-MM-yyyy').format(item.photoCreatedAt!),
              style: _mutedStyle(context).copyWith(fontWeight: FontWeight.w500),
            ),
            spacing,
          ],
          // 2. Phrase (concept term)
          if (item.conceptTerm != null && item.conceptTerm!.isNotEmpty) ...[
            Text(
              item.conceptTerm!,
              style: _bodyStyle(context),
              softWrap: true,
            ),
            spacing,
          ],
          if (item.conceptDescription != null && item.conceptDescription!.isNotEmpty) ...[
            Text(
              item.conceptDescription!,
              style: _bodyStyle(context),
              softWrap: true,
            ),
            spacing,
          ],
          // 3. Datetime (only when line 1 showed attribution, so date is shown here)
          if (item.photoCreatedAt != null &&
              (item.conceptAttribution != null && item.conceptAttribution!.trim().isNotEmpty)) ...[
            Text(
              DateFormat.yMd().add_Hm().format(item.photoCreatedAt!),
              style: _mutedStyle(context),
            ),
            spacing,
          ],
          // 4. Category (topics)
          if (item.topics.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: item.topics.map((topic) {
                return Text(
                  topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                      ? topic['icon'] as String
                      : '📁',
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(20)),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

