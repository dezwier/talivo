import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/offline_note.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_scroll_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leave_lesson_dialog.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/presentation/coordinators/kept_board_coordinator.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/symbols/data/handwriting_service.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_lesson.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbol_lesson_controller.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbols_controller.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/lesson/symbol_lesson_view.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_board_tile.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_card_overlay.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_filter_sheet.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Learn tab in Symbols mode: the symbols of the learning language's script, on the Learn
/// tab's hub ([LearnHubLayout]): today's lessons (New, Review, Practice), then the symbols'
/// Leitner bins. A language with several decks (Hiragana, Katakana) has a filter on the bins card
/// that picks the decks the lessons and the bins are about. A lesson runs here in the Learn tab's
/// lesson widgets.
class SymbolsScreen extends StatefulWidget {
  const SymbolsScreen({
    super.key,
    this.isCurrentTab = true,
    this.service = const SymbolsService(),
  });

  /// When false, the board is not loaded until the tab is first shown.
  final bool isCurrentTab;
  final SymbolsService service;

  static const listKey = 'symbols-hub-list';
  static const failedKey = 'symbols-failed';
  static const lessonKey = 'symbols-lesson';
  static const startKey = 'symbols-lesson-start';

  static const filterKey = 'symbols-filter';
  static String binCardKey(String key) => 'symbols-bin-card-$key';

  @override
  State<SymbolsScreen> createState() => SymbolsScreenState();
}

class SymbolsScreenState extends State<SymbolsScreen> with KeptBoardCoordinator {
  final ScrollController _scrollController = ScrollController();
  late final SymbolsController _controller = SymbolsController(service: widget.service);
  late final AuthProvider _auth;
  late final SymbolLessonController _lesson = SymbolLessonController(auth: _auth)
    ..onAnswersKept = _keepLesson;

  /// Whose lesson is on screen: `user|native|learning`. Another user or pair ends it.
  String? _lessonOwner;
  int? _lessonUserId;

  /// A symbol's card open over the hub (from a bin).
  SymbolCard? _reading;

  @override
  SymbolsController get keptBoard => _controller;

  @override
  bool get hubInView => widget.isCurrentTab && !_lesson.onScreen;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _auth.addListener(_syncPair);
    _controller.addListener(_prepareLessons);
    _lesson.addListener(_prepareLessons);
    scheduleMicrotask(_syncPair);
  }

  /// The sounds and the handwriting model are fetched once the hub shows, well before the first
  /// drawing; for a board that comes during a lesson, once that is over.
  void _prepareLessons() {
    final board = _controller.board;
    if (board == null) return;
    MlKitHandwritingReader.useModel(board.learningLanguage, board.handwritingModel); // a kept board's too
    if (!_lesson.onScreen) _controller.keepLessonsAhead();
  }

  @override
  void didUpdateWidget(covariant SymbolsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) scheduleMicrotask(_resume);
    // A card left open would keep Back for itself on the other tabs.
    if (!widget.isCurrentTab && oldWidget.isCurrentTab) _reading = null;
  }

  @override
  void dispose() {
    _auth.removeListener(_syncPair);
    _lesson.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  User? get _user => _auth.currentUser;

  static String? _owner(User? user) => user == null ? null : '${user.id}|${user.langNative}|${user.langLearning}';

  void _resume() {
    if (!mounted || !widget.isCurrentTab) return;
    final user = _user;
    unawaited(_controller.resume(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  /// Follows the signed-in user and their languages; the board loads once the tab is shown.
  void _syncPair() {
    if (!mounted) return;
    final user = _user;
    if (_lesson.onScreen && _owner(user) != _lessonOwner) _lesson.abandon(); // its answers are kept
    if (!widget.isCurrentTab) {
      _controller.forgetUnless(user?.id);
      return;
    }
    unawaited(_controller.setPair(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  /// Scrolls the hub back to the top when the tab is reselected.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  Future<void> _start(SymbolLessonKind kind) async {
    if (beforeStart case final pending?) await pending;
    final board = _controller.board;
    final user = _user;
    if (!mounted || board == null || user == null) return;
    final started = _lesson.start(
      kind,
      nativeLanguage: _controller.nativeLanguage ?? user.langNative,
      board: board,
      counts: _controller.counts,
    );
    if (started) {
      _lessonOwner = _owner(user);
      _lessonUserId = user.id;
      return;
    }
    if (_lesson.onScreen) return;
    final l10n = AppLocalizations.of(context)!;
    AppSnackbar.showNeutral(
      context,
      switch (kind) {
        SymbolLessonKind.learn => l10n.symbolsNewAllInDeck,
        SymbolLessonKind.review => l10n.symbolsReviewNothingDue,
        SymbolLessonKind.practice => l10n.symbolsPracticeEmpty,
      },
    );
    unawaited(_controller.refresh()); // the board said otherwise: it is out of date
  }

  void _reportDone() {
    final recorded = _lesson.recorded;
    _lesson.closeReport();
    unawaited(reloadAfterLesson(recorded));
  }

  /// The close button or the edge swipe during a lesson: answers ask whether to keep them.
  Future<void> _leave() async {
    if (_lesson.showReport) return _reportDone();
    if (!_lesson.hasAnswers) {
      await _lesson.leave(save: false);
      return;
    }
    final save = await showLeaveLessonDialog(context);
    if (save == null || !mounted) return;
    if (!save) {
      await _lesson.leave(save: false);
      return;
    }
    unawaited(reloadAfterLesson(_lesson.leave(save: true)));
  }

  /// What the lesson learned or reviewed goes into the board on the device.
  Future<void> _keepLesson({required Set<String> learned, required Set<String> reviewed}) => keepLesson(
        (user, native, learning) => widget.service.patchKeptBoard(
            userId: user, nativeLanguage: native, learningLanguage: learning, learned: learned, reviewed: reviewed),
        lessonUser: _lessonUserId,
        native: _lesson.nativeLanguage,
        learning: _lesson.learningLanguage,
      );

  /// A bin of the chart: its symbols as the Cards tab's grid shows them.
  void _openBin(LeitnerBinData bin) {
    final board = _controller.picked;
    if (board == null) return;
    final columns = SymbolBoardTile.columnsFor(board);
    unawaited(showLeitnerBinSheet<SymbolCard>(
      context,
      bin: bin,
      settings: board.leitner,
      items: symbolBinCards(board, bin.bin),
      tileOf: (context, card, onTap) => LayoutBuilder(
        builder: (context, cell) => SymbolBoardTile(board: board, card: card, height: cell.maxHeight, onTap: onTap),
      ),
      columnsFor: (_) => columns,
      heightFor: SymbolBoardTile.cellHeight,
      spacing: SymbolBoardTile.gap,
      keyOf: (card) => ValueKey<String>(SymbolsScreen.binCardKey(card.key)),
      onOpen: (card) => setState(() => _reading = card),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(title: l10n.studyModeSymbols, description: l10n.symbolsHubDescription, icon: Icons.draw_rounded),
        Expanded(
          child: AppSnackbarHost(
            child: ListenableBuilder(
              listenable: Listenable.merge([_controller, _auth, _lesson]),
              builder: (context, _) => Stack(
                fit: StackFit.expand,
                children: [
                  AppRefreshIndicator(
                    onRefresh: _controller.refresh,
                    child: LearnHubScrollView(
                      controller: _scrollController,
                      scrollKey: SymbolsScreen.listKey,
                      child: _hub(context, l10n),
                    ),
                  ),
                  SymbolCardOverlay(
                    card: _lesson.onScreen ? null : _reading,
                    board: _controller.board,
                    onClose: () => setState(() => _reading = null),
                  ),
                  // The lesson over the hub, as on the Learn tab.
                  if (_lesson.onScreen)
                    overlayDismissScope(
                      enabled: true,
                      onDismiss: () => unawaited(_leave()),
                      child: Material(
                        key: const ValueKey<String>(SymbolsScreen.lessonKey),
                        color: Theme.of(context).colorScheme.surface,
                        // Its buttons stay above Apple's floating tab bar.
                        child: ClearOfBottomBar(
                          child: SymbolLessonView(
                            controller: _lesson,
                            onFinish: _lesson.finish,
                            onDismiss: () => unawaited(_leave()),
                            onReportDone: _reportDone,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _hub(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final learning = _user?.langLearning?.trim().toLowerCase();
    final board = _controller.board;
    final online = context.watch<ConnectivityProvider>().isOnline;
    final greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: HubGreeting(languageCode: learning, subtitle: l10n.symbolsHubDescription),
        ),
        const OfflineNote(),
      ],
    );
    Widget alone(Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [greeting, Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), child: child)],
        );
    if (_user == null) return alone(const SizedBox.shrink());
    if (online ? board == null && _controller.failed : _controller.needsApi) {
      return alone(Padding(
        key: const ValueKey<String>(SymbolsScreen.failedKey),
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
        child: Column(
          children: [
            Icon(Icons.cloud_off_rounded, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              online ? l10n.symbolsLoadFailed : l10n.needsConnection,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            // Offline there is nothing to retry: the board loads once the connection is back.
            if (online) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: () => unawaited(_controller.refresh()), child: Text(l10n.commonRetry)),
            ],
          ],
        ),
      ));
    }
    if (board == null) return alone(const LearnHubLoadingPlaceholder());
    final idle = !_lesson.onScreen;
    final counts = _controller.counts;
    final deck = _controller.deck;
    final deckSize = counts.deckCards.length;
    final practiceSize = counts.practiceCards.length;
    final picked = _controller.picked ?? board;
    void Function()? start(SymbolLessonKind kind) => idle ? () => unawaited(_start(kind)) : null;
    return LearnHubLayout(
      header: greeting,
      sessionCards: KeyedSubtree(
        key: const ValueKey<String>(SymbolsScreen.startKey),
        child: LearnHubSessionCards(
          dueCount: counts.dueCards.length,
          newAvailableCount: counts.freshCount,
          practiceEligibleCount: practiceSize,
          masteredFraction: counts.masteredFraction,
          started: deckSize > 0,
          canStart: idle,
          countsRefreshing: beforeStart != null,
          newLessonSize: counts.newCards.isEmpty ? symbolNewLessonSize : counts.newCards.length,
          learnSubtitle: counts.newCards.isEmpty ? l10n.symbolsNewAllInDeck : deck?.name,
          practiceSubtitle:
              practiceSize > 0 ? l10n.symbolsPracticeDeck(practiceSize) : l10n.symbolsPracticeEmpty,
          onReview: start(SymbolLessonKind.review),
          onLearn: start(SymbolLessonKind.learn),
          onPractice: start(SymbolLessonKind.practice),
        ),
      ),
      // The decks to learn are picked in the filter, as the Words' topics are.
      chartAction: board.decks.length > 1
          ? HeaderChipButton(
              key: const ValueKey<String>(SymbolsScreen.filterKey),
              icon: Icons.filter_list,
              tooltip: l10n.filterFiltersTitle,
              onPressed: idle
                  ? () => unawaited(showSymbolFilterSheet(
                        context,
                        decks: board.decks,
                        selected: _controller.deckKeys,
                        onChanged: _controller.selectDecks,
                      ))
                  : null,
              size: 30,
              badge: _controller.isFiltered,
            )
          : null,
      chart: LeitnerDistributionCard(
        distribution: symbolLeitnerDistribution(picked),
        userId: _user?.id ?? 0,
        onBinTap: idle ? _openBin : null,
        countsRefreshing: reloadsAfterLesson,
      ),
      footer: const [SizedBox(height: LearnHubLayout.bottomGap)],
    );
  }
}
