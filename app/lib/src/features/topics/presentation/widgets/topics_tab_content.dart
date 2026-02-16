import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/topic_drawer.dart';
import 'package:archipelago/src/features/topics/presentation/controllers/topics_controller.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/empty_section_placeholder.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_dialog.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

class TopicsTabContent extends StatefulWidget {
  const TopicsTabContent({
    super.key,
  });

  @override
  State<TopicsTabContent> createState() => _TopicsTabContentState();
}

class _TopicsTabContentState extends State<TopicsTabContent>
    with AutomaticKeepAliveClientMixin {
  late TopicsController _controller;
  final _tutorialYourTopicsKey = GlobalKey();
  final _tutorialAddButtonKey = GlobalKey();
  final _tutorialPublicTopicsKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    _controller = TopicsController(authProvider, topicsProvider);
    _controller.waitForAuthAndLoadTopics();
    _controller.addListener(_onControllerChanged);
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

  void _showTutorialStep() {
    _removeTutorialOverlay();
    final overlay = Overlay.of(context);
    final step = _tutorialStep;
    const messages = [
      'Topic Islands\n\nThis is your Topics Island screen. A topic Island is a collection of cards they lets you talk comfortably about a particular topic in your language.\n\nHere you can manage your topics: create your own, follow topics others created, share private ones with others and see public community topics.\n\nTap anywhere to continue.',
      'These are your topic islands. These are topics you created, you followed, or topics that someone shared with you. All of these will show up by default in your dictionary and your lessons.',
      'Create new topic islands here! You can add existing or new cards to them.',
      'These are public topic islands made by the community. Following them will automatically add their cards to your dictionary and lessons.',
    ];
    final keys = [_tutorialYourTopicsKey, _tutorialAddButtonKey, _tutorialPublicTopicsKey];
    final isIntroStep = step == 0;
    if (!isIntroStep && step > keys.length) return;
    final key = isIntroStep ? null : keys[step - 1];
    final message = messages[step];
    final isLast = step == messages.length - 1;

    _tutorialOverlayEntry = OverlayEntry(
      builder: (overlayContext) {
        final size = MediaQuery.sizeOf(overlayContext);
        Rect? highlightRect;
        double? tooltipTop;
        double? tooltipBottom;
        double? tooltipLeft;
        double? tooltipRight;
        if (isIntroStep) {
          tooltipTop = 48.0;
          tooltipLeft = 24.0;
          tooltipRight = 24.0;
        } else {
          final box = key!.currentContext?.findRenderObject() as RenderBox?;
          Rect? targetRect;
          if (box != null && box.hasSize) {
            targetRect = box.localToGlobal(Offset.zero) & box.size;
          }
          highlightRect = targetRect?.inflate(8);
          if (highlightRect != null) {
            const topMargin = 16.0;
            const bottomMargin = 24.0;
            const maxTooltipHeight = 320.0;
            final rect = highlightRect!;
            final bottomLimit = size.height - bottomMargin;
            final preferredBelow = rect.bottom + 12;
            if (preferredBelow + maxTooltipHeight <= bottomLimit) {
              tooltipTop = preferredBelow.clamp(topMargin, bottomLimit - maxTooltipHeight);
            } else if (rect.top - 12 - maxTooltipHeight >= topMargin) {
              tooltipBottom = size.height - (rect.top - 12);
            } else {
              tooltipTop = (rect.bottom - maxTooltipHeight).clamp(topMargin, bottomLimit - maxTooltipHeight);
            }
            tooltipLeft = rect.left.clamp(16.0, size.width - 280);
          }
        }
        final introParts = isIntroStep && message.contains('\n\n')
            ? message.split('\n\n')
            : null;
        return SizedBox.expand(
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (isLast) {
                      _removeTutorialOverlay();
                    } else {
                      setState(() {
                        _tutorialStep++;
                        _showTutorialStep();
                      });
                    }
                  },
                ),
              ),
              if (!isIntroStep && highlightRect != null)
                IgnorePointer(
                  child: CustomPaint(
                    size: size,
                    painter: _TutorialBarrierPainter(
                      barrierColor: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.2),
                      highlightRect: highlightRect!,
                      highlightRadius: 8,
                    ),
                  ),
                ),
              if (isIntroStep)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: Theme.of(overlayContext).colorScheme.scrim.withValues(alpha: 0.2),
                    ),
                  ),
                ),
              if (isIntroStep || tooltipTop != null || tooltipBottom != null)
                Positioned(
                  left: tooltipLeft ?? 16.0,
                  top: tooltipBottom == null ? tooltipTop : null,
                  bottom: tooltipBottom,
                  right: tooltipRight,
                  child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: tooltipRight != null ? size.width - 48 : 280),
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(12),
                    color: Theme.of(overlayContext).colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (introParts != null && introParts.length >= 2) ...[
                            Text(
                              introParts[0],
                              style: Theme.of(overlayContext).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              introParts.sublist(1).join('\n\n'),
                              style: Theme.of(overlayContext).textTheme.bodyMedium,
                            ),
                          ] else
                            Text(
                              message,
                              style: Theme.of(overlayContext).textTheme.bodyMedium,
                            ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (step > 0)
                                TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _tutorialStep--;
                                      _showTutorialStep();
                                    });
                                  },
                                  child: const Text('Previous'),
                                ),
                              if (step > 0) const SizedBox(width: 8),
                              TextButton(
                                onPressed: () {
                                  if (isLast) {
                                    _removeTutorialOverlay();
                                  } else {
                                    setState(() {
                                      _tutorialStep++;
                                      _showTutorialStep();
                                    });
                                  }
                                },
                                child: Text(isLast ? 'Done' : 'Next'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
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

    if (currentUser == null) {
      AppSnackbar.showError(context, 'Please log in to view topic details');
      return;
    }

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
          onPressed: () => showCreateTopicDialog(context),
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
    final ownTopics = _controller.getMergedOwnTopics();
    final categorizedCommunity = _controller.categorizeCommunityTopics();
    final publicTopics = categorizedCommunity['public'] ?? [];
    final hasOwnTopics = ownTopics.isNotEmpty;
    final isBigScreen =
        MediaQuery.sizeOf(context).width >= AppTypography.wideScreenBreakpoint;

    return RefreshIndicator(
      onRefresh: () => _controller.loadTopics(),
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionTitle(
                                'Your Topic Islands',
                                Icons.folder_special_outlined,
                                inlineAfterTitle: _buildCreateTopicButton(),
                                trailing: _buildInfoButton(),
                              ),
                              Expanded(
                                child: SingleChildScrollView(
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
                                          )
                                        : Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets
                                                  .fromLTRB(0.0, 0.0, 0.0, 8.0),
                                              child: Text(
                                                'These are your owned topics: created, shared with you, and followed by you. They show up in dictionary and lessons.',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: Theme.of(context)
                                                          .colorScheme
                                                          .onSurface
                                                          .withValues(
                                                              alpha: 0.6),
                                                    ),
                                              ),
                                            ),
                                            EmptySectionPlaceholder(
                                              message: 'Empty',
                                              onCreateTopic: () =>
                                                  showCreateTopicDialog(
                                                      context),
                                            ),
                                          ],
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildSectionTitle(
                                'Public Topic Islands',
                                Icons.public_outlined,
                              ),
                              Expanded(
                                child: SingleChildScrollView(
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
                                          )
                                        : const EmptySectionPlaceholder(
                                            message:
                                                'No public topics available',
                                          ),
                                  ),
                                ),
                              ),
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
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 0),
              children: [
                if (hasOwnTopics) ...[
                  _buildSectionTitle(
                    'Your Topic Islands',
                    Icons.folder_special_outlined,
                    inlineAfterTitle: _buildCreateTopicButton(),
                    trailing: _buildInfoButton(),
                  ),
                  RepaintBoundary(
                    key: _tutorialYourTopicsKey,
                    child: TopicSectionCard(
                      topics: ownTopics,
                      topicCardCounts: _controller.topicCardCounts,
                      onTopicTap: (topic) => _openTopicDrawer(context, topic),
                      onTopicUpdated: _controller.updateTopicInState,
                      isOwnTopicsSection: true,
                    ),
                  ),
                ] else ...[
                  _buildSectionTitle(
                    'Your Topic Islands',
                    Icons.folder_special_outlined,
                    inlineAfterTitle: _buildCreateTopicButton(),
                    trailing: _buildInfoButton(),
                  ),
                  RepaintBoundary(
                    key: _tutorialYourTopicsKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 8.0),
                          child: Text(
                            'These are your owned topics: created, shared with you, and followed by you. They show up in dictionary and lessons.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.6),
                                ),
                          ),
                        ),
                        EmptySectionPlaceholder(
                          message: 'Empty',
                          onCreateTopic: () => showCreateTopicDialog(context),
                        ),
                      ],
                    ),
                  ),
                ],
                _buildSectionTitle(
                  'Public Topic Islands',
                  Icons.public_outlined,
                ),
                if (publicTopics.isNotEmpty)
                  RepaintBoundary(
                    key: _tutorialPublicTopicsKey,
                    child: TopicSectionCard(
                      topics: publicTopics,
                      topicCardCounts: _controller.topicCardCounts,
                      onTopicTap: (topic) => _openTopicDrawer(context, topic),
                      onTopicUpdated: _controller.updateTopicInState,
                      isOwnTopicsSection: false,
                    ),
                  )
                else
                  RepaintBoundary(
                    key: _tutorialPublicTopicsKey,
                    child: const EmptySectionPlaceholder(
                      message: 'No public topics available',
                    ),
                  ),
              ],
      ),
    );
  }
}

class _TutorialBarrierPainter extends CustomPainter {
  final Color barrierColor;
  final Rect highlightRect;
  final double highlightRadius;

  _TutorialBarrierPainter({
    required this.barrierColor,
    required this.highlightRect,
    required this.highlightRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final highlightPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(highlightRect, Radius.circular(highlightRadius)),
      );
    final path = Path.combine(PathOperation.difference, fullPath, highlightPath);
    canvas.drawPath(path, Paint()..color = barrierColor);
  }

  @override
  bool shouldRepaint(covariant _TutorialBarrierPainter oldDelegate) =>
      oldDelegate.highlightRect != highlightRect ||
      oldDelegate.barrierColor != barrierColor;
}
