import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/public_topic_islands_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class PublicTopicIslandsDrawer extends StatefulWidget {
  final ScrollController? scrollController;

  const PublicTopicIslandsDrawer({
    super.key,
    this.scrollController,
  });

  @override
  State<PublicTopicIslandsDrawer> createState() =>
      _PublicTopicIslandsDrawerState();
}

class _PublicTopicIslandsDrawerState extends State<PublicTopicIslandsDrawer> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.topicsPublicTopicIslands,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: widget.scrollController,
                padding: EdgeInsets.zero,
                children: [
                  PublicTopicIslandsCardSection(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PublicTopicIslandsCardSection extends StatefulWidget {
  final EdgeInsetsGeometry padding;
  final ValueChanged<Topic>? onTopicUpdated;

  const PublicTopicIslandsCardSection({
    super.key,
    this.padding = EdgeInsets.zero,
    this.onTopicUpdated,
  });

  @override
  State<PublicTopicIslandsCardSection> createState() =>
      _PublicTopicIslandsCardSectionState();
}

class _PublicTopicIslandsCardSectionState
    extends State<PublicTopicIslandsCardSection> {
  static const int _initialPageSize = 15;
  static const int _loadMorePageSize = 5;

  List<Topic> _publicTopics = [];
  int _publicTotal = 0;
  Map<int, int> _topicCardCounts = {};
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadPublicTopics();
  }

  Future<void> _loadPublicTopics() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final result = await TopicService.getPublicTopicsPage(
        limit: _initialPageSize,
        offset: 0,
      );
      final topics = List<Topic>.from(result['topics'] as List<dynamic>);
      final totalRaw = result['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : topics.length);

      if (!mounted) return;
      setState(() {
        _publicTopics = topics;
        _publicTotal = total;
      });
      await _loadAllCardCounts();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMorePublicTopics() async {
    if (_isLoadingMore || _publicTopics.length >= _publicTotal) return;
    setState(() => _isLoadingMore = true);
    try {
      final result = await TopicService.getPublicTopicsPage(
        limit: _loadMorePageSize,
        offset: _publicTopics.length,
      );
      final newTopics = List<Topic>.from(result['topics'] as List<dynamic>);
      final totalRaw = result['total'];
      final total = totalRaw is int
          ? totalRaw
          : (totalRaw is num ? totalRaw.toInt() : _publicTopics.length);
      if (!mounted) return;
      setState(() {
        _publicTopics = List<Topic>.from(_publicTopics)..addAll(newTopics);
        _publicTotal = total;
        _isLoadingMore = false;
      });
      if (newTopics.isNotEmpty) {
        await _loadCardCountsForTopics(newTopics);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _loadAllCardCounts() async {
    if (_publicTopics.isEmpty) return;
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentUser = authProvider.currentUser;
      final languagesToShow = <String>[];
      if (currentUser != null) {
        final nativeLang = currentUser.langNative;
        final learningLang = currentUser.langLearning;
        if (nativeLang.isNotEmpty) {
          languagesToShow.add(nativeLang);
        }
        if (learningLang != null &&
            learningLang.isNotEmpty &&
            learningLang != nativeLang) {
          languagesToShow.add(learningLang);
        }
      }
      if (languagesToShow.isEmpty) {
        languagesToShow.add('en');
      }
      final topicUserPairs = _publicTopics
          .map((t) => MapEntry(t.id, t.createdByUserId as int?))
          .toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languagesToShow,
      );

      if (!mounted) return;
      final countsMap = result?['counts'] as Map<String, int>?;
      final counts = countsMap != null
          ? Map<int, int>.fromEntries(
              countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)),
            )
          : <int, int>{};
      setState(() {
        _topicCardCounts = counts;
      });
    } catch (_) {
      // Keep prior counts on failure.
    }
  }

  Future<void> _loadCardCountsForTopics(List<Topic> topics) async {
    if (topics.isEmpty) return;
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentUser = authProvider.currentUser;
      final languagesToShow = <String>[];
      if (currentUser != null) {
        final nativeLang = currentUser.langNative;
        final learningLang = currentUser.langLearning;
        if (nativeLang.isNotEmpty) {
          languagesToShow.add(nativeLang);
        }
        if (learningLang != null &&
            learningLang.isNotEmpty &&
            learningLang != nativeLang) {
          languagesToShow.add(learningLang);
        }
      }
      if (languagesToShow.isEmpty) {
        languagesToShow.add('en');
      }
      final topicUserPairs =
          topics.map((t) => MapEntry(t.id, t.createdByUserId as int?)).toList();
      final result = await DictionaryService.instance.getTopicCounts(
        topicUserPairs: topicUserPairs,
        visibleLanguageCodes: languagesToShow,
      );

      if (!mounted) return;
      final countsMap = result?['counts'] as Map<String, int>?;
      if (countsMap == null) return;
      final newCounts = Map<int, int>.fromEntries(
        countsMap.entries.map((e) => MapEntry(int.parse(e.key), e.value)),
      );
      setState(() {
        _topicCardCounts = Map<int, int>.from(_topicCardCounts)
          ..addAll(newCounts);
      });
    } catch (_) {}
  }

  void _onTopicTap(Topic topic) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;
    if (currentUser == null) return;
    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
      onTopicUpdated: _onTopicUpdated,
    );
  }

  void _onTopicUpdated(Topic updatedTopic) {
    final index = _publicTopics.indexWhere((t) => t.id == updatedTopic.id);
    if (index == -1) return;
    setState(() {
      final updated = List<Topic>.from(_publicTopics);
      updated[index] = updatedTopic;
      _publicTopics = updated;
    });
    widget.onTopicUpdated?.call(updatedTopic);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: widget.padding,
      child: _isLoading
          ? const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator()),
            )
          : _errorMessage != null
              ? SizedBox(
                  height: 220,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          l10n.topicsErrorLoadingItems,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _loadPublicTopics,
                          child: Text(l10n.commonRetry),
                        ),
                      ],
                    ),
                  ),
                )
              : PublicTopicIslandsCard(
                  topics: _publicTopics,
                  topicCardCounts: _topicCardCounts,
                  onTopicTap: _onTopicTap,
                  onTopicUpdated: _onTopicUpdated,
                  total: _publicTotal,
                  hasMore: _publicTopics.length < _publicTotal,
                  onLoadMore: _loadMorePublicTopics,
                  isLoadingMore: _isLoadingMore,
                ),
    );
  }
}

void showPublicTopicIslandsDrawer(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => PublicTopicIslandsDrawer(
        scrollController: scrollController,
      ),
    ),
  );
}
