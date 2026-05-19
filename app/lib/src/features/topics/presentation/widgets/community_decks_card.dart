import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/empty_section_placeholder.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CommunityDecksCard extends StatelessWidget {
  final List<Topic> topics;
  final Map<int, int> topicCardCounts;
  final ValueChanged<Topic> onTopicTap;
  final ValueChanged<Topic> onTopicUpdated;
  final int total;
  final bool hasMore;
  final VoidCallback? onLoadMore;
  final bool isLoadingMore;
  final int? initialVisibleCount;
  final Key? repaintKey;
  final String? header;
  /// When true, renders nothing if [topics] is empty (for split public deck sections).
  final bool hideWhenEmpty;

  const CommunityDecksCard({
    super.key,
    required this.topics,
    required this.topicCardCounts,
    required this.onTopicTap,
    required this.onTopicUpdated,
    required this.total,
    required this.hasMore,
    this.onLoadMore,
    this.isLoadingMore = false,
    this.initialVisibleCount,
    this.repaintKey,
    this.header,
    this.hideWhenEmpty = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    if (topics.isEmpty) {
      if (hideWhenEmpty) {
        return const SizedBox.shrink();
      }
      return RepaintBoundary(
        key: repaintKey,
        child: EmptySectionPlaceholder(
          message: l10n.topicsNoCommunityDecksAvailable,
          isOffline: !isOnline,
          offlineMessage: !isOnline ? l10n.offlineReconnectToContinue : null,
        ),
      );
    }

    return RepaintBoundary(
      key: repaintKey,
      child: TopicSectionCard(
        header: header,
        topics: topics,
        topicCardCounts: topicCardCounts,
        onTopicTap: onTopicTap,
        onTopicUpdated: onTopicUpdated,
        isOwnTopicsSection: false,
        total: total,
        hasMore: hasMore,
        onLoadMore: onLoadMore,
        isLoadingMore: isLoadingMore,
        initialVisibleCount: initialVisibleCount,
      ),
    );
  }
}
