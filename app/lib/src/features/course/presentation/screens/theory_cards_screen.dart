import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/course/presentation/controllers/theory_cards_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_overlay.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_category_visuals.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_cards_level_header.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_title_bar.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Cards tab in Theory mode: the theory cards the learner has learned, level by level, each
/// level's under the Course path's stops in path order, each card with its title and key; a tap
/// opens the card over the tab, the grid dimmed behind it. A level folds: only the level where the
/// learner is on the path starts open; a tap on a level's heading opens or folds it.
class TheoryCardsScreen extends StatefulWidget {
  const TheoryCardsScreen({
    super.key,
    this.isCurrentTab = true,
    this.service = const CourseService(),
    this.onOpenLearn,
  });

  /// When false, the cards are not loaded until the tab is first shown.
  final bool isCurrentTab;
  final CourseService service;

  /// The empty note's button: Learn (the Course in Theory mode).
  final VoidCallback? onOpenLearn;

  static const groupHeaderKey = 'theory-cards-group-header';
  static const placeholderKey = 'theory-cards-placeholder';
  static const emptyKey = 'theory-cards-empty';
  static const failedKey = 'theory-cards-failed';
  static const noPairKey = 'theory-cards-no-pair';

  /// A card to read, over the dimmed grid.
  static const cardKey = 'theory-cards-card';

  @override
  State<TheoryCardsScreen> createState() => TheoryCardsScreenState();
}

class TheoryCardsScreenState extends State<TheoryCardsScreen> {
  final ScrollController _scrollController = ScrollController();
  late final TheoryCardsController _controller = TheoryCardsController(service: widget.service);
  final ValueNotifier<int?> _count = ValueNotifier<int?>(null);
  late final AuthProvider _auth;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _auth.addListener(_syncPair);
    _controller.addListener(_syncCount);
    CourseResetSignal.instance.addListener(_resume);
    scheduleMicrotask(_syncPair);
  }

  @override
  void didUpdateWidget(covariant TheoryCardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) scheduleMicrotask(_resume);
    // A card left open would keep Back for itself on the other tabs.
    if (!widget.isCurrentTab && oldWidget.isCurrentTab) _reading = null;
  }

  @override
  void dispose() {
    _auth.removeListener(_syncPair);
    CourseResetSignal.instance.removeListener(_resume);
    _controller.removeListener(_syncCount);
    _controller.dispose();
    _count.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  User? get _user => _auth.currentUser;

  /// Lessons may have learned cards meanwhile (or a reset emptied the deck), or the language changed.
  void _resume() {
    if (!mounted || !widget.isCurrentTab) return;
    final user = _user;
    unawaited(_controller.course.resume(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  /// Follows the signed-in user and their languages; off the tab only drops another user's cards.
  void _syncPair() {
    if (!mounted) return;
    final user = _user;
    if (!widget.isCurrentTab) {
      _controller.course.forgetUnless(user?.id);
      return;
    }
    unawaited(_controller.course.setPair(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  void _syncCount() {
    final board = _controller.course.board;
    _count.value = board == null ? null : _controller.count;
    if (board == null) {
      _reading = null; // signed out or another pair: the card goes with the board
      _levelOpen.clear(); // and the levels opened or folded by hand
    }
  }

  /// Scrolls back to the top when the Cards tab is reselected.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  /// The card shown to read, over the dimmed grid.
  CourseStep? _reading;

  void _open(CourseStep step) => setState(() => _reading = step);

  /// Levels opened or folded by hand; the rest follow [_hereLevel].
  final Map<String, bool> _levelOpen = {};

  /// The level open by itself: where the learner is on the path, or, without a learned card there
  /// yet, the last level with one (the one before).
  String? _hereLevel(List<String> levels) {
    final here = _controller.course.path.reached?.cefr;
    return levels.contains(here) ? here : (levels.isEmpty ? null : levels.last);
  }

  bool _isOpen(String cefr, String? here) => _levelOpen[cefr] ?? cefr == here;

  void _toggleLevel(String cefr, String? here) =>
      setState(() => _levelOpen[cefr] = !_isOpen(cefr, here));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _auth]),
      builder: (context, _) => Stack(
        fit: StackFit.expand,
        children: [
          AppRefreshIndicator(
            onRefresh: _controller.course.refresh,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(child: CardsTitleBar(cardCountListenable: _count)),
                const SliverToBoxAdapter(child: SizedBox(height: 8)),
                ..._content(context, l10n),
                // Past the end, room for Apple's floating tab bar.
                SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
              ],
            ),
          ),
          // Fades in and out over the grid; the card grows in a little as it opens.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            layoutBuilder: (current, previous) =>
                Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
            child: switch (_reading) {
              final step? when _controller.course.board != null => TheoryCardOverlay(
                  key: const ValueKey<String>(TheoryCardsScreen.cardKey),
                  onClose: () => setState(() => _reading = null),
                  child: TheoryCardPreview(
                    key: ValueKey<int>(step.id),
                    step: step,
                    service: widget.service,
                    learningLanguage: _controller.course.board?.learningLanguage,
                    padding: EdgeInsets.zero,
                  ),
                ),
              _ => const SizedBox.shrink(),
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _content(BuildContext context, AppLocalizations l10n) {
    final user = _user;
    final course = _controller.course;
    final hasPair = (user?.langLearning ?? '').trim().isNotEmpty && (user?.langNative ?? '').trim().isNotEmpty;
    if (user == null) return const [];
    if (!hasPair) {
      return [
        _note(TheoryCardsScreen.noPairKey, Icons.translate_rounded, l10n.authSelectNativeAndLearningLanguage),
      ];
    }
    if (course.board == null && course.failed) {
      return [
        _note(
          TheoryCardsScreen.failedKey,
          Icons.cloud_off_rounded,
          l10n.courseBoardLoadFailed,
          action: OutlinedButton(onPressed: () => unawaited(course.refresh()), child: Text(l10n.commonRetry)),
        ),
      ];
    }
    if (course.board == null) return _placeholder();
    final groups = _controller.groups;
    if (groups.isEmpty) {
      final onOpenLearn = widget.onOpenLearn;
      return [
        _note(
          TheoryCardsScreen.emptyKey,
          Icons.style_outlined,
          l10n.theoryCardsEmpty,
          action: onOpenLearn == null ? null : FilledButton.tonal(onPressed: onOpenLearn, child: Text(l10n.navLearn)),
        ),
      ];
    }
    final levels = [...{for (final group in groups) group.cefr}];
    final here = _hereLevel(levels);
    return [
      for (final cefr in levels) ...[
        SliverToBoxAdapter(
          child: TheoryCardsLevelHeader(
            cefr: cefr,
            count: groups.where((g) => g.cefr == cefr).fold(0, (sum, g) => sum + g.cards.length),
            open: _isOpen(cefr, here),
            onTap: () => _toggleLevel(cefr, here),
          ),
        ),
        if (_isOpen(cefr, here))
          for (final group in groups.where((g) => g.cefr == cefr)) ..._group(group),
      ],
    ];
  }

  List<Widget> _group(TheoryDeckGroup group) => [
        SliverToBoxAdapter(child: _GroupHeader(group: group)),
        _grid(
          childCount: group.cards.length,
          builder: (context, i) {
            final step = group.cards[i];
            return TheoryDeckTile(
              step: step,
              cardKey: _controller.keyOf(step.id),
              keyPending: _controller.keyPending(step.id),
              onTap: () => _open(step),
            );
          },
        ),
      ];

  static Widget _grid({required int childCount, required NullableIndexedWidgetBuilder builder}) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisExtent: TheoryDeckTile.height,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          delegate: SliverChildBuilderDelegate(builder, childCount: childCount),
        ),
      );

  /// The board loading: a group header and a few tiles, pulsing at their final sizes.
  List<Widget> _placeholder() => [
        const SliverToBoxAdapter(child: _GroupHeaderPlaceholder()),
        _grid(
          childCount: 6,
          builder: (context, i) => const SizedBox(
            key: ValueKey<String>(TheoryCardsScreen.placeholderKey),
            height: TheoryDeckTile.height,
            child: TheoryDeckTilePlaceholder(),
          ),
        ),
      ];

  Widget _note(String key, IconData icon, String text, {Widget? action}) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: Padding(
        key: ValueKey<String>(key),
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
        child: Column(
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            if (action != null) ...[const SizedBox(height: 16), action],
          ],
        ),
      ),
    );
  }
}

/// A stop's name ("Sounds", "Forms 2") with its icon in the category's colour and how many of its
/// cards are learned (its level is the heading above).
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.group});

  final TheoryDeckGroup group;

  static const height = 52.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final ink = TheoryCardTopic.of(group.stop.category).ink(theme.brightness);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    return SizedBox(
      key: const ValueKey<String>(TheoryCardsScreen.groupHeaderKey),
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(shape: BoxShape.circle, color: ink.withValues(alpha: 0.14)),
              child: Icon(courseStopIcon(group.stop), color: ink, size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      courseStopLabel(group.stop, l10n),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${group.cards.length}',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupHeaderPlaceholder extends StatelessWidget {
  const _GroupHeaderPlaceholder();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _GroupHeader.height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: LearnPulsingPlaceholder(
          builder: (context, fill) => Row(
            children: [
              Container(width: 30, height: 30, decoration: BoxDecoration(shape: BoxShape.circle, color: fill)),
              const SizedBox(width: 10),
              Container(
                  width: 120,
                  height: 18,
                  decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(6))),
            ],
          ),
        ),
      ),
    );
  }
}
