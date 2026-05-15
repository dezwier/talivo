import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_tutorial.dart';

/// Centered topic row + attribution / photo date shown on dictionary card faces.
class DictionaryItemCenteredConceptMetadata extends StatelessWidget {
  final PairedDictionaryItem item;
  final bool showTopicIcons;
  final ValueChanged<Map<String, dynamic>>? onTopicTap;
  final bool includeTutorialWrappers;
  final GlobalKey? tutorialConceptInfoKey;

  const DictionaryItemCenteredConceptMetadata({
    super.key,
    required this.item,
    required this.showTopicIcons,
    this.onTopicTap,
    required this.includeTutorialWrappers,
    this.tutorialConceptInfoKey,
  });

  bool _hasVisibleMetadata() {
    final hasTopics = showTopicIcons && item.topics.isNotEmpty;
    return hasTopics || _conceptMetaText() != null;
  }

  String? _conceptMetaText() {
    final attribution = item.conceptAttribution?.trim();
    if (attribution != null && attribution.isNotEmpty) {
      return attribution;
    }
    if (item.photoCreatedAt != null) {
      return DateFormat('dd-MM-yyyy').format(item.photoCreatedAt!);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasVisibleMetadata()) return const SizedBox.shrink();

    final metaText = _conceptMetaText();
    final hasTopics = showTopicIcons && item.topics.isNotEmpty;

    final baseColor = Theme.of(context).colorScheme.onSurface;
    final metaStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: baseColor.withValues(alpha: 0.62),
        );
    final metaBaseline = (metaStyle?.fontSize ?? 12).toDouble();
    final topicWidgets = hasTopics
        ? item.topics.map<Widget>((topic) {
            final topicTitleRaw = (topic['title'] ??
                    topic['name'] ??
                    topic['label'] ??
                    topic['topic'] ??
                    '')
                .toString()
                .trim();
            final topicTitle =
                topicTitleRaw.isNotEmpty ? topicTitleRaw : 'Topic';
            final displayWidget = Baseline(
              baseline: metaBaseline,
              baselineType: TextBaseline.alphabetic,
              child: Text(topicTitle, style: metaStyle),
            );
            if (onTopicTap == null) return displayWidget;
            return InkWell(
              onTap: () => onTopicTap!(topic),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 1),
                child: displayWidget,
              ),
            );
          }).toList(growable: false)
        : const <Widget>[];

    return wrapDictionaryItemConceptInfo(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 9,
            children: [
              ...topicWidgets,
              if (hasTopics && metaText != null)
                Baseline(
                  baseline: metaBaseline,
                  baselineType: TextBaseline.alphabetic,
                  child: Text(
                    '•',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: baseColor.withValues(alpha: 0.62),
                        ),
                  ),
                ),
              if (metaText != null)
                Baseline(
                  baseline: metaBaseline,
                  baselineType: TextBaseline.alphabetic,
                  child: Text(
                    metaText,
                    textAlign: TextAlign.center,
                    style: metaStyle,
                  ),
                ),
            ],
          ),
        ],
      ),
      includeTutorialWrappers: includeTutorialWrappers,
      tutorialKey: tutorialConceptInfoKey,
    );
  }
}

bool dictionaryItemHasVisibleCenteredConceptMetadata({
  required PairedDictionaryItem item,
  required bool showTopicIcons,
}) {
  final hasTopics = showTopicIcons && item.topics.isNotEmpty;
  if (hasTopics) return true;
  final attribution = item.conceptAttribution?.trim();
  if (attribution != null && attribution.isNotEmpty) return true;
  return item.photoCreatedAt != null;
}
