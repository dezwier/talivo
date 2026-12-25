import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_deck.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/course/presentation/controllers/theory_cards_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_cards_chapter.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_cards_chapter_header.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_title_bar.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Cards tab in Theory mode: the theory cards the learner has learned in chapters, a topic at a
/// level ("Sounds A1", [theoryDeckGroups]) in path order, each a small card that turns
/// ([TheoryDeckTile]); a tap opens the full cards over the tab at that card ([CardStackView]), the
/// view button picks what their fronts show ([CardsView]). A chapter folds: only the chapter where
/// the learner is on the path starts open; a tap on a chapter's heading opens or folds it.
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

  static const placeholderKey = 'theory-cards-placeholder';
  static const emptyKey = 'theory-cards-empty';
  static const failedKey = 'theory-cards-failed';
  static const noPairKey = 'theory-cards-no-pair';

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
    // Cards left open would keep Back for themselves on the other tabs.
    if (!widget.isCurrentTab && oldWidget.isCurrentTab) _open = null;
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
      _open = null; // signed out or another pair: the cards go with the board
      _chapterOpen.clear(); // and the chapters opened or folded by hand
    }
  }

  /// Scrolls back to the top when the Cards tab is reselected.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  /// The step whose full card was opened: the full cards show over the grid.
  int? _open;

  /// Chapters opened or folded by hand ([TheoryDeckGroup.key]); the rest follow [_hereChapter].
  final Map<String, bool> _chapterOpen = {};

  /// The chapter open by itself: the one of the learner's stop on the path, or, without a learned
  /// card there yet, the last chapter (the one learned before).
  String? _hereChapter(List<TheoryDeckGroup> groups) {
    final here = _controller.course.path.reached;
    for (final group in groups) {
      if (here != null && group.holds(here)) return group.key;
    }
    return groups.isEmpty ? null : groups.last.key;
  }

  bool _isOpen(TheoryDeckGroup group, String? here) => _chapterOpen[group.key] ?? group.key == here;

  void _toggle(TheoryDeckGroup group, String? here) =>
      setState(() => _chapterOpen[group.key] = !_isOpen(group, here));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, _auth, CardsView.instance]),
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
          if (_controller.groups.isNotEmpty)
            CardsFloatingButtons(covered: _fullCardsOpen, children: const [CardsViewButton()]),
          if (_fullCardsOpen) _fullCards(),
        ],
      ),
    );
  }

  bool get _fullCardsOpen => _open != null && _controller.course.board != null;

  /// Every learned card in the grid's order, the folded chapters' too.
  Widget _fullCards() {
    final steps = [for (final group in _controller.groups) ...group.cards];
    final test = CardsView.instance.test;
    return CardStackView(
      itemCount: steps.length,
      initialIndex: steps.indexWhere((step) => step.id == _open),
      onClose: () => setState(() => _open = null),
      itemBuilder: (context, index) {
        final step = steps[index];
        final card = _controller.cardOf(step.id);
        return CardStackItem(
          child: TheoryCardPreview(
            key: ValueKey<String>('${step.id}|$test|${card != null}'),
            step: step,
            card: card,
            test: test,
            service: widget.service,
            learningLanguage: _controller.course.board?.learningLanguage,
            padding: EdgeInsets.zero,
          ),
        );
      },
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
    final here = _hereChapter(groups);
    return [
      for (final group in groups)
        SliverToBoxAdapter(
          child: TheoryCardsChapter(
            key: ValueKey<String>(group.key),
            group: group,
            open: _isOpen(group, here),
            onToggle: () => _toggle(group, here),
            tile: (step) => TheoryDeckTile(
              step: step,
              card: _controller.cardOf(step.id),
              pending: _controller.keyPending(step.id),
              test: CardsView.instance.test,
              onTap: () => setState(() => _open = step.id),
            ),
          ),
        ),
    ];
  }

  static Widget _grid({required int childCount, required NullableIndexedWidgetBuilder builder}) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisExtent: TheoryDeckTile.height,
            mainAxisSpacing: CardTileRow.defaultSpacing,
            crossAxisSpacing: CardTileRow.defaultSpacing,
          ),
          delegate: SliverChildBuilderDelegate(builder, childCount: childCount),
        ),
      );

  /// The board loading: a group header and a few tiles, pulsing at their final sizes.
  List<Widget> _placeholder() => [
        const SliverToBoxAdapter(child: TheoryCardsChapterHeaderPlaceholder()),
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
