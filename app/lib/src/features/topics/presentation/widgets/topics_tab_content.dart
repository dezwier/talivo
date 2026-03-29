import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/features/topics/presentation/controllers/topics_controller.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/empty_section_placeholder.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/common_widgets/login_prompt_banner.dart';

class TopicsTabContent extends StatefulWidget {
  /// When false, initial data load is deferred until the tab is first shown.
  final bool isCurrentTab;
  final void Function()? onNavigateToProfile;
  /// When false, section title rows omit the info button (hub supplies a single info control).
  final bool showSectionInfoButtons;

  const TopicsTabContent({
    super.key,
    this.isCurrentTab = true,
    this.onNavigateToProfile,
    this.showSectionInfoButtons = true,
  });

  @override
  State<TopicsTabContent> createState() => TopicsTabContentState();
}

class TopicsTabContentState extends State<TopicsTabContent>
    with AutomaticKeepAliveClientMixin {
  late TopicsController _controller;
  final _tutorialYourTopicsKey = GlobalKey();
  final _tutorialAddButtonKey = GlobalKey();
  final _tutorialPublicTopicsKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;
  bool _hasPerformedInitialLoad = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    _controller = TopicsController(authProvider, topicsProvider);
    _controller.addListener(_onControllerChanged);
    // waitForAuthAndLoadTopics() is called when tab is first shown (see build()).
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _removeTutorialOverlay() {
    _tutorialOverlayEntry?.remove();
    _tutorialOverlayEntry = null;
  }

  void _startTopicsTutorial() {
    _tutorialStep = 0;
    _showTutorialStep();
  }

  /// Starts the topic islands tutorial (used by Cards hub info button).
  void startTopicsTutorial() => _startTopicsTutorial();

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final l10n = AppLocalizations.of(context)!;
    final config = TutorialStepConfig(
      messages: [
        l10n.tutorialTopicsIntro,
        l10n.tutorialTopicsYourIslands,
        l10n.tutorialTopicsAddButton,
        l10n.tutorialTopicsPublic,
      ],
      keys: [_tutorialYourTopicsKey, _tutorialAddButtonKey, _tutorialPublicTopicsKey],
    );
    if (_tutorialStep > 0 && _tutorialStep > config.keys.length) return;
    final overlay = Overlay.of(context);
    _tutorialOverlayEntry = createTutorialOverlayEntry(
      context: context,
      step: _tutorialStep,
      config: config,
      onRemove: _removeTutorialOverlay,
      onStepChanged: (newStep) {
        setState(() {
          _tutorialStep = newStep;
          _showTutorialStep();
        });
      },
    );
    overlay.insert(_tutorialOverlayEntry!);
  }

  @override
  void dispose() {
    _removeTutorialOverlay();
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _openTopicDrawer(BuildContext context, topic) {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final currentUser = authProvider.currentUser;

    if (currentUser == null) return;

    showTopicDrawer(
      context: context,
      topic: topic,
      currentUser: currentUser,
      onTopicUpdated: _controller.updateTopicInState,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (widget.isCurrentTab && !_hasPerformedInitialLoad) {
      _hasPerformedInitialLoad = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.waitForAuthAndLoadTopics();
      });
    }

    // Only show full-screen spinner on initial load; keep old content visible during refresh
    if (_controller.isLoading && !_controller.hasLoadedOnce) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_controller.errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Error loading topics',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                _controller.errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => _controller.loadTopics(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    return _buildTopicsView();
  }

  Widget _buildSectionTitle(
    String title,
    IconData icon, {
    Widget? inlineAfterTitle,
    Widget? trailing,
    int? totalCount,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 16.0, 0.0, 12.0),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          if (totalCount != null) ...[
            const SizedBox(width: 4),
            Text(
              '($totalCount)',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                  ),
            ),
          ],
          if (inlineAfterTitle != null) ...[
            const SizedBox(width: 4),
            inlineAfterTitle,
          ],
          if (trailing != null) ...[
            const Spacer(),
            trailing,
          ],
        ],
      ),
    );
  }

  Widget _buildCreateTopicButton() => RepaintBoundary(
        key: _tutorialAddButtonKey,
        child: IconButton(
          icon: const Icon(Icons.add, size: 22),
          onPressed: () {
            final auth = Provider.of<AuthProvider>(context, listen: false);
            showCreateTopicDialog(
              context,
              isSubscriber: auth.currentUser?.isSubscriber ?? false,
              onOpenPremiumDrawer: () {
                Navigator.of(context).pop();
                showPremiumComparisonDrawer(context);
              },
            );
          },
          tooltip: 'Create topic',
          style: IconButton.styleFrom(
            visualDensity: VisualDensity.compact,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.all(4),
          ),
        ),
      );

  Widget _buildInfoButton() => IconButton(
        icon: Icon(
          Icons.info_outline,
          size: 20,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
        ),
        onPressed: _startTopicsTutorial,
        style: IconButton.styleFrom(
          padding: const EdgeInsets.all(4),
          minimumSize: const Size(32, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        tooltip: 'How topics work',
      );

  Widget _buildTopicsView() {
    final isLoggedIn = Provider.of<AuthProvider>(context).isLoggedIn;
    final ownTopics = _controller.getMergedOwnTopics();
    final categorizedCommunity = _controller.categorizeCommunityTopics();
    final publicTopics = categorizedCommunity['public'] ?? [];
    final hasOwnTopics = isLoggedIn && ownTopics.isNotEmpty;
    final isBigScreen =
        MediaQuery.sizeOf(context).width >= AppTypography.wideScreenBreakpoint;

    return RefreshIndicator(
      onRefresh: () => _controller.refresh(),
      child: isBigScreen
          ? LayoutBuilder(
              builder: (context, constraints) {
                return SizedBox(
                  height: constraints.maxHeight,
                  child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isLoggedIn) ...[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionTitle(
                                'Your Topic Islands',
                                Icons.folder_special_outlined,
                                inlineAfterTitle: _buildCreateTopicButton(),
                                trailing: widget.showSectionInfoButtons ? _buildInfoButton() : null,
                                totalCount: _controller.ownSectionTotal,
                              ),
                              Expanded(
                                child: SingleChildScrollView(
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 24.0),
                                    child: RepaintBoundary(
                                    key: _tutorialYourTopicsKey,
                                    child: hasOwnTopics
                                        ? TopicSectionCard(
                                            topics: ownTopics,
                                            topicCardCounts:
                                                _controller.topicCardCounts,
                                            onTopicTap: (topic) =>
                                                _openTopicDrawer(context, topic),
                                            onTopicUpdated: _controller
                                                .updateTopicInState,
                                            isOwnTopicsSection: true,
                                            total: _controller.ownSectionTotal,
                                            onLoadMore: _controller.loadMoreOwnTopics,
                                            isLoadingMore: _controller.isLoadingMoreOwn,
                                          )
                                        : EmptySectionPlaceholder(
                                            message: AppLocalizations.of(
                                                    context)!
                                                .topicsNoPersonalTopicsAvailable,
                                          ),
                                  ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isLoggedIn) const SizedBox(width: 16),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!isLoggedIn) const SizedBox(height: 6),
                              _buildSectionTitle(
                                AppLocalizations.of(context)!.topicsPublicTopicIslands,
                                Icons.public_outlined,
                                totalCount: _controller.publicTotal,
                              ),
                              Expanded(
                                child: SingleChildScrollView(
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 24.0),
                                    child: RepaintBoundary(
                                    key: _tutorialPublicTopicsKey,
                                        child: publicTopics.isNotEmpty
                                        ? TopicSectionCard(
                                            topics: publicTopics,
                                            topicCardCounts:
                                                _controller.topicCardCounts,
                                            onTopicTap: (topic) =>
                                                _openTopicDrawer(context, topic),
                                            onTopicUpdated: _controller
                                                .updateTopicInState,
                                            isOwnTopicsSection: false,
                                            total: _controller.publicTotal,
                                            hasMore: _controller.publicHasMore,
                                            onLoadMore: _controller.loadMorePublicTopics,
                                            isLoadingMore: _controller.isLoadingMorePublic,
                                            initialVisibleCount: isLoggedIn ? null : 7,
                                          )
                                        : EmptySectionPlaceholder(
                                            message:
                                                AppLocalizations.of(context)!.topicsNoPublicTopicsAvailable,
                                          ),
                                  ),
                                  ),
                                ),
                              ),
                              if (!isLoggedIn) ...[
                                const SizedBox(height: 16),
                                Center(
                                  child: LoginPromptBanner(
                                  message: AppLocalizations.of(context)!.topicsLogInToCreateTopicIslands,
                                  onTap: widget.onNavigateToProfile,
                                ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16.0, 0, 16.0, 24.0),
              children: [
                if (isLoggedIn) ...[
                  if (hasOwnTopics) ...[
                    _buildSectionTitle(
                      AppLocalizations.of(context)!.topicsYourTopicIslands,
                      Icons.folder_special_outlined,
                      inlineAfterTitle: _buildCreateTopicButton(),
                      trailing: widget.showSectionInfoButtons ? _buildInfoButton() : null,
                      totalCount: _controller.ownSectionTotal,
                    ),
                    RepaintBoundary(
                      key: _tutorialYourTopicsKey,
                      child: TopicSectionCard(
                        topics: ownTopics,
                        topicCardCounts: _controller.topicCardCounts,
                        onTopicTap: (topic) => _openTopicDrawer(context, topic),
                        onTopicUpdated: _controller.updateTopicInState,
                        isOwnTopicsSection: true,
                        total: _controller.ownSectionTotal,
                        onLoadMore: _controller.loadMoreOwnTopics,
                        isLoadingMore: _controller.isLoadingMoreOwn,
                      ),
                    ),
                  ] else ...[
                    _buildSectionTitle(
                      AppLocalizations.of(context)!.topicsYourTopicIslands,
                      Icons.folder_special_outlined,
                      inlineAfterTitle: _buildCreateTopicButton(),
                      trailing: widget.showSectionInfoButtons ? _buildInfoButton() : null,
                      totalCount: _controller.ownSectionTotal,
                    ),
                    RepaintBoundary(
                      key: _tutorialYourTopicsKey,
                      child: EmptySectionPlaceholder(
                        message: AppLocalizations.of(context)!
                            .topicsNoPersonalTopicsAvailable,
                      ),
                    ),
                  ],
                ],
                if (!isLoggedIn) const SizedBox(height: 5),
                _buildSectionTitle(
                  AppLocalizations.of(context)!.topicsPublicTopicIslands,
                  Icons.public_outlined,
                  totalCount: _controller.publicTotal,
                ),
                const SizedBox(height: 5),
                if (publicTopics.isNotEmpty)
                  RepaintBoundary(
                    key: _tutorialPublicTopicsKey,
                    child: TopicSectionCard(
                      topics: publicTopics,
                      topicCardCounts: _controller.topicCardCounts,
                      onTopicTap: (topic) => _openTopicDrawer(context, topic),
                      onTopicUpdated: _controller.updateTopicInState,
                      isOwnTopicsSection: false,
                      total: _controller.publicTotal,
                      hasMore: _controller.publicHasMore,
                      onLoadMore: _controller.loadMorePublicTopics,
                      isLoadingMore: _controller.isLoadingMorePublic,
                      initialVisibleCount: isLoggedIn ? null : 7,
                    ),
                  )
                else
                  RepaintBoundary(
                    key: _tutorialPublicTopicsKey,
                    child: EmptySectionPlaceholder(
                      message: AppLocalizations.of(context)!.topicsNoPublicTopicsAvailable,
                    ),
                  ),
                if (!isLoggedIn) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: LoginPromptBanner(
                      message: AppLocalizations.of(context)!.topicsLogInToCreateTopicIslands,
                      onTap: widget.onNavigateToProfile,
                    ),
                  ),
                ],
              ],
      ),
    );
  }
}

