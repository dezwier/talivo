part of 'dictionary_item.dart';

String? _parsedScriptLabelFromHint(String? hint) {
  if (hint == null) return null;
  final t = hint.trim();
  final m = RegExp(r'^script:\s*(.+)$', caseSensitive: false).firstMatch(t);
  return m?.group(1)?.trim();
}

extension _DictionaryItemMetadata on _DictionaryItemWidgetState {
  String? _conceptMetaText() {
    final attribution = widget.item.conceptAttribution?.trim();
    if (attribution != null && attribution.isNotEmpty) {
      return attribution;
    }
    if (widget.item.photoCreatedAt != null) {
      return DateFormat('dd-MM-yyyy').format(widget.item.photoCreatedAt!);
    }
    return null;
  }

  Widget _buildCenteredConceptMetadata(
    BuildContext context, {
    required bool includeTutorialWrappers,
  }) {
    final metaText = _conceptMetaText();
    final showTopicIcons = widget.showTopicIconsInCenteredMetadata;
    final hasTopics = showTopicIcons && widget.item.topics.isNotEmpty;
    if (!hasTopics && metaText == null) return const SizedBox.shrink();

    final baseColor = Theme.of(context).colorScheme.onSurface;
    final metaStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: baseColor.withValues(alpha: 0.62),
        );
    final metaBaseline = (metaStyle?.fontSize ?? 12).toDouble();
    final topicWidgets = hasTopics
        ? widget.item.topics.map<Widget>((topic) {
            final icon =
                topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                    ? topic['icon'] as String
                    : '📁';
            final topicTitleRaw = (topic['title'] ??
                    topic['name'] ??
                    topic['label'] ??
                    topic['topic'] ??
                    '')
                .toString()
                .trim();
            final showTitleWithIcon = metaText == null && topicTitleRaw.isNotEmpty;

            final iconOnlyWidget = Baseline(
              baseline: metaBaseline,
              baselineType: TextBaseline.alphabetic,
              child: Text(
                icon,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 18,
                    ),
              ),
            );
            final iconWithTitleWidget = Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                iconOnlyWidget,
                const SizedBox(width: 2),
                Baseline(
                  baseline: metaBaseline,
                  baselineType: TextBaseline.alphabetic,
                  child: Text(topicTitleRaw, style: metaStyle),
                ),
              ],
            );
            final displayWidget =
                showTitleWithIcon ? iconWithTitleWidget : iconOnlyWidget;
            if (widget.onTopicTap == null) return displayWidget;
            return InkWell(
              onTap: () => widget.onTopicTap!(topic),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 1),
                child: displayWidget,
              ),
            );
          }).toList(growable: false)
        : const <Widget>[];

    return _wrapConceptInfo(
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
    );
  }
}
