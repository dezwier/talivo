import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/clear_of_bottom_bar.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/common_widgets/offline_note.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/data/new_course_store.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_cefr.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_lesson_controller.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/course/presentation/controllers/rules_filter.dart';
import 'package:archipelago/src/features/course/presentation/widgets/filter/rules_filter_sheet.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_restart_helper.dart';
import 'package:archipelago/src/common_widgets/in_place_page.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_board_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_overlay.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_strip.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_stop_sheet.dart';
import 'package:archipelago/src/features/course/presentation/widgets/course_lesson_start_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/lesson/course_lesson_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/new_course_sheet.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_deck_tile.dart';
import 'package:archipelago/src/features/course/domain/course_bins.dart';
import 'package:archipelago/src/features/course/domain/course_strip.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leave_lesson_dialog.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_layout.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_loading_placeholder.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_scroll_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_distribution_card.dart';
import 'package:archipelago/src/features/membership/data/free_pack_service.dart';
import 'package:archipelago/src/features/membership/domain/premium_focus.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/pack_finished_sheet.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_next_line.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/presentation/coordinators/kept_board_coordinator.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Bottom-nav Course tab: the theory cards of the learner's language pair, on the Learn tab's hub
/// ([LearnHubLayout]): on top today's card (a strip of the goose board around the current stop,
/// with today's lessons as on the Learn tab: Review when cards are due, else New, and the other two
/// in its band), then the cards' Leitner bins. The path card opens the whole board (a goose board per CEFR level, a stop per category) in place. A
/// lesson runs here in the Learn tab's lesson widgets; a stop lists its cards to read. Practice is
/// over the whole deck.
class CourseScreen extends StatefulWidget {
  const CourseScreen({
    super.key,
    this.isCurrentTab = true,
    this.service = const CourseService(),
  });

  /// When false, the board is not loaded until the tab is first shown.
  final bool isCurrentTab;
  final CourseService service;

  static const listKey = 'course-path-list';
  static const preparingKey = 'course-preparing';
  static const failedKey = 'course-failed';
  static const noPairKey = 'course-no-pair';
  static const lessonKey = 'course-lesson';
  static const filterButtonKey = ValueKey<String>('course-filter');

  static String binCardKey(int id) => 'course-bin-card-$id';

  /// The board, in place over the hub.
  static const boardKey = 'course-board';

  /// A card to read, over the dimmed hub or board.
  static const cardKey = 'course-card';

  @override
  State<CourseScreen> createState() => CourseScreenState();
}

class CourseScreenState extends State<CourseScreen> with KeptBoardCoordinator {
  final ScrollController _scrollController = ScrollController();
  late final CourseController _controller = CourseController(service: widget.service);
  late final AuthProvider _auth;
  late final CourseLessonController _lesson = CourseLessonController(auth: _auth, service: widget.service)
    ..onAnswersKept = _keepLesson;

  /// Which cards the lessons take and the bins count.
  final RulesFilter _filter = RulesFilter();

  /// Whose lesson is on screen: `user|native|learning`. Another user or pair ends it.
  String? _lessonOwner;

  /// Lesson starts on their way (waiting for the last lesson to be in the board, or for its cards):
  /// the board page does not open over a lesson about to show.
  int _startsPending = 0;

  bool get _lessonComing => _lesson.onScreen || _lesson.starting != null || _startsPending > 0;

  /// The whole board, shown in place over the hub (the strip opens it), as a lesson is.
  bool _boardShown = false;

  /// The card shown to read over the dimmed hub or board, and [back]: what closing it goes
  /// back to (the sheet it was opened from).
  ({CourseStep step, VoidCallback? back})? _reading;

  /// The check for a new course, or its message, is on its way.
  bool _tellingNewCourse = false;

  /// The course was reset while the tab was away: the next [_resume] loads the board as a new one.
  bool _restartOnResume = false;

  @override
  CourseController get keptBoard => _controller;

  @override
  bool get hubInView => widget.isCurrentTab && !_lesson.onScreen;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _auth.addListener(_syncPair);
    CourseResetSignal.instance.addListener(_onCourseReset);
    _controller
      ..addListener(_dropPagesWithoutBoard)
      ..addListener(_controller.keepLessonCards);
    scheduleMicrotask(_syncPair);
  }

  /// The board is gone (signed out, another pair): the board and a card shown in place go too.
  void _dropPagesWithoutBoard() {
    if (_controller.board != null) return;
    _boardShown = false;
    _reading = null;
  }

  @override
  void didUpdateWidget(covariant CourseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) scheduleMicrotask(_resume);
  }

  /// The Course of a pair was reset in Settings: a lesson open for that user and pair is closed
  /// without keeping its answers (they would bring the progress back), then the board loads again.
  void _onCourseReset() {
    final signal = CourseResetSignal.instance;
    final owner = '${signal.userId}|${signal.nativeLanguage}|${signal.learningLanguage}';
    if (mounted && _lesson.onScreen && owner == _lessonOwner) {
      if (_lesson.showReport) {
        _lesson.closeReport();
      } else {
        unawaited(_lesson.leave(save: false));
      }
    }
    if (widget.isCurrentTab) {
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
    } else {
      _restartOnResume = true;
    }
    _resume(restart: true);
  }

  /// Lessons may have answered theory cards meanwhile, or the language may have changed.
  void _resume({bool restart = false}) {
    if (!mounted || !widget.isCurrentTab) return;
    final user = _user;
    final fresh = restart || _restartOnResume;
    _restartOnResume = false;
    unawaited(_controller
        .resume(
          userId: user?.id,
          nativeLanguage: user?.langNative,
          learningLanguage: user?.langLearning,
          restart: fresh,
        )
        .then((_) => _tellNewCourse()));
  }

  @override
  void dispose() {
    _auth.removeListener(_syncPair);
    CourseResetSignal.instance.removeListener(_onCourseReset);
    _controller.removeListener(_dropPagesWithoutBoard);
    _lesson.dispose();
    _filter.dispose();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  User? get _user => _auth.currentUser;

  /// Follows the signed-in user and their languages; the board loads once the tab is shown. Off
  /// the tab, a sign-out or another user still drops the board at once.
  void _syncPair() {
    if (!mounted) return;
    final user = _user;
    if (_lesson.onScreen && _owner(user) != _lessonOwner) _lesson.abandon(); // its answers are kept
    if (!widget.isCurrentTab) {
      _controller.forgetUnless(user?.id);
      return;
    }
    final before = _controller.board;
    unawaited(_controller
        .setPair(userId: user?.id, nativeLanguage: user?.langNative, learningLanguage: user?.langLearning)
        .then((_) {
      if (_controller.board != before) unawaited(_tellNewCourse());
    }));
  }

  /// Scrolls the course back to the start when the Course tab is reselected.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  static String? _owner(User? user) => user == null ? null : '${user.id}|${user.langNative}|${user.langLearning}';

  /// A card to read, over the dimmed hub or board; closing it goes [back] (to the sheet it came from).
  /// A card that takes Premium opens Premium.
  void _open(CourseStep step, {VoidCallback? back}) {
    if (step.locked) return unawaited(_showPremium('theory_card', courseNormalizeCefr(step.cefr)));
    setState(() => _reading = (step: step, back: back));
  }

  /// Premium for [level], then the board again: bought, its levels are open.
  Future<void> _showPremium(String source, String? level, {String? finished}) async {
    await showPremiumComparisonDrawer(
      context,
      source: source,
      focus: level == null || level.isEmpty ? null : PremiumFocus.level(level, finished: finished),
    );
    if (mounted) await _controller.refresh();
  }

  /// A free learner through the free level: the message about it, once.
  Future<void> _tellFinishedLevel() async {
    final user = _user;
    final path = _controller.path;
    final finished = path.finishedFreeLevel;
    final board = _controller.board;
    if (user == null || finished == null || board == null || _lessonComing) return;
    final first = await FreePackService.firstTime(
      userId: user.id,
      learning: board.learningLanguage,
      what: 'theory-$finished',
    );
    if (!first || !mounted) return;
    final wanted = await showPackFinishedSheet(context, finished: finished, next: path.premiumLevel!, theory: true);
    if (wanted && mounted) await _showPremium('theory_finished', path.premiumLevel, finished: finished);
  }

  /// The hub is on screen with nothing over it: a message can show.
  bool get _hubFree =>
      mounted &&
      widget.isCurrentTab &&
      !_lessonComing &&
      !reloadsAfterLesson &&
      !_boardShown &&
      _reading == null &&
      (ModalRoute.of(context)?.isCurrent ?? true);

  /// A newer version of the course is ready: the message about it, once. Later: it stays in
  /// Settings. One that finds something over the hub waits for the next time the tab is shown.
  Future<void> _tellNewCourse() async {
    final user = _user;
    final board = _controller.board;
    if (_tellingNewCourse || user == null || board == null || board.steps.isEmpty || !_hubFree) return;
    _tellingNewCourse = true;
    try {
      final owner = _owner(user);
      final (native, learning) = (board.nativeLanguage, board.learningLanguage);
      final generation = await widget.service.newGeneration(nativeLanguage: native, learningLanguage: learning);
      if (generation == null) return;
      final shown = await NewCourseStore.wasShown(
          userId: user.id, native: native, learning: learning, generation: generation);
      if (shown || !_hubFree || _owner(_user) != owner) return;
      await NewCourseStore.markShown(userId: user.id, native: native, learning: learning, generation: generation);
      if (!mounted) return;
      final wanted = await showNewCourseSheet(context, language: _newCourseLanguage(learning));
      if (wanted && mounted && _owner(_user) == owner) await _startNewCourse(user.id, native, learning);
    } catch (_) {
      // Offline or a server error: asked again the next time the tab is shown.
    } finally {
      _tellingNewCourse = false;
    }
  }

  String _newCourseLanguage(String code) => getLanguageDisplayName(
        context,
        Language(code: code, name: code.toUpperCase(), hasGender: false, hasMultipleArticles: false),
      );

  /// The new course; [CourseResetSignal] loads its board.
  Future<void> _startNewCourse(int userId, String native, String learning) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      await restartCourse(
          service: widget.service, userId: userId, native: native, learning: learning, startNew: true);
      if (mounted) AppSnackbar.showSuccess(context, l10n.newCourseStarted);
    } catch (_) {
      if (mounted) AppSnackbar.showError(context, l10n.newCourseFailed);
    }
  }

  void _closeCard() {
    final back = _reading?.back;
    setState(() => _reading = null);
    back?.call();
  }

  /// A stop of the board (never one after the current stop: the board keeps those locked): its
  /// cards, with Learn on the stop to go to next. A lesson closes the board first: it ends on the hub.
  void _openStop(CourseStop stop) {
    final current = stop.key == _controller.currentStop?.key;
    unawaited(showCourseStopSheet(
      context,
      stop: stop,
      onOpenCard: (step) => _open(step, back: () => _openStop(stop)),
      onLearn: current && !_lesson.onScreen
          ? () {
              _closeBoard();
              unawaited(_start(CourseLessonKind.learn));
            }
          : null,
    ));
  }

  /// The strip: the whole board, in place; not while a lesson is on its way.
  void _openBoard() {
    if (_lessonComing) return;
    _controller.showCurrentLevel();
    setState(() => _boardShown = true);
  }

  void _closeBoard() {
    if (_boardShown) setState(() => _boardShown = false);
  }

  /// The board's Next chip: the board closes, the New lesson of the stop to go to next starts.
  void _continueFromBoard() {
    _closeBoard();
    unawaited(_start(CourseLessonKind.learn));
  }

  /// A bin of the chart: its cards as the Cards tab's grid shows them, a card on a stop the path
  /// keeps locked shown locked.
  void _openBin(LeitnerBinData bin) {
    final board = _controller.board;
    if (board == null) return;
    unawaited(showLeitnerBinSheet<CourseStep>(
      context,
      bin: bin,
      settings: board.leitner,
      items: courseBinCards(board, bin.bin, path: _controller.path, where: _where),
      tileOf: (context, step, onTap) => TheoryDeckTile(step: step, card: null, pending: false, onTap: onTap),
      heightFor: (_) => TheoryDeckTile.height,
      keyOf: (step) => ValueKey<String>(CourseScreen.binCardKey(step.id)),
      isLocked: (step) => _controller.path.isCardLocked(step.id),
      onOpen: (step) => _open(step, back: () => _openBin(bin)),
    ));
  }

  /// A lesson of the start card.
  void _startFromCard(CourseLessonKind kind) => unawaited(_start(kind));

  /// The filter, while it narrows the cards; null otherwise (the lessons then take every card).
  bool Function(CourseStep step)? get _where => _filter.isActive ? _filter.matches : null;

  CourseLessonCounts get _counts =>
      CourseLessonCounts.of(_controller.levels, path: _controller.path, where: _where);

  /// The filters of the lessons: every made card of the board to pick from.
  void _openFilter() => unawaited(showRulesFilterSheet(
        context,
        filter: _filter,
        steps: () => [
          for (final step in _controller.board?.steps ?? const <CourseStep>[])
            if (step.hasCard) step,
        ],
      ));

  Future<void> _start(CourseLessonKind kind) async {
    _startsPending++;
    final CourseLessonStart result;
    final CourseLessonCounts counts;
    final User? user;
    try {
      if (beforeStart case final pending?) await pending;
      final board = _controller.board;
      user = _user;
      if (!mounted || board == null || user == null) return;
      counts = _counts;
      if (kind == CourseLessonKind.learn && counts.newBlocked == CourseNewBlocked.premium) {
        return unawaited(_showPremium('theory_level', _controller.path.premiumLevel, finished: _controller.path.finishedFreeLevel));
      }
      result = await _lesson.start(
        kind,
        userId: user.id,
        nativeLanguage: board.nativeLanguage,
        learningLanguage: board.learningLanguage,
        counts: counts,
      );
    } finally {
      _startsPending--;
    }
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    switch (result) {
      case CourseLessonStart.started:
        _lessonOwner = _owner(user);
      case CourseLessonStart.nothingToAsk:
        AppSnackbar.showNeutral(
            context,
            switch (kind) {
              CourseLessonKind.learn => switch (counts.newBlocked) {
                  CourseNewBlocked.comingSoon => l10n.courseLessonNewComingSoon,
                  CourseNewBlocked.filtered => l10n.rulesFilterNoMatch,
                  _ => l10n.courseLessonNewAllInDeck,
                },
              CourseLessonKind.review => l10n.courseReviewNothingDue,
              CourseLessonKind.practice => l10n.courseLessonPracticeEmpty,
            });
        unawaited(_controller.refresh()); // the board said otherwise: it is out of date
      case CourseLessonStart.failed:
        AppSnackbar.showWarning(context, isOnline ? l10n.courseLessonLoadFailed : l10n.needsConnection);
      case CourseLessonStart.busy:
        break;
    }
  }

  void _reportDone() {
    final recorded = _lesson.recorded;
    _lesson.closeReport();
    _reloadAfter(recorded);
  }

  /// The close button or the edge swipe during a lesson: as on the Learn tab, answers ask whether
  /// to keep them.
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
    _reloadAfter(_lesson.leave(save: true));
  }

  void _reloadAfter(Future<bool> recorded) => unawaited(reloadAfterLesson(recorded).then((_) {
        if (mounted) unawaited(_tellFinishedLevel());
      }));

  /// What the lesson learned or reviewed goes into the board on the device.
  Future<void> _keepLesson({required Set<int> learned, required Set<int> reviewed}) => keepLesson(
        (user, native, learning) => widget.service.patchKeptBoard(
            userId: user, nativeLanguage: native, learningLanguage: learning, learned: learned, reviewed: reviewed),
        lessonUser: _lesson.userId,
        native: _lesson.nativeLanguage,
        learning: _lesson.learningLanguage,
      );

  String? _learningLanguageName(BuildContext context, String? code) {
    if (code == null || code.isEmpty) return null;
    final languages = Provider.of<LanguagesProvider?>(context)?.languages ?? const <Language>[];
    for (final language in languages) {
      if (language.code == code) return getLanguageDisplayName(context, language);
    }
    return code;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(title: l10n.navCourse, description: l10n.courseBoardDescription, icon: Icons.route_rounded),
        Expanded(
          child: AppSnackbarHost(
            child: ListenableBuilder(
              listenable: Listenable.merge([_controller, _auth, _lesson, _filter]),
              builder: (context, _) => Stack(
                fit: StackFit.expand,
                children: [
                  AppRefreshIndicator(
                    onRefresh: _controller.refresh,
                    child: LearnHubScrollView(
                      controller: _scrollController,
                      scrollKey: CourseScreen.listKey,
                      child: _hub(context, l10n),
                    ),
                  ),
                  // The board, in place over the hub, under a lesson.
                  if (_boardShown && _controller.board != null)
                    InPlacePage(
                      key: const ValueKey<String>(CourseScreen.boardKey),
                      title: l10n.coursePathTitle,
                      onClose: _closeBoard,
                      child: CourseBoardView(
                        controller: _controller,
                        onOpenStop: _openStop,
                        onContinue: _lessonComing ? null : _continueFromBoard,
                      ),
                    ),
                  // A card to read over the dimmed hub or board; it fades in and out.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    layoutBuilder: (current, previous) =>
                        Stack(fit: StackFit.expand, children: [...previous, if (current != null) current]),
                    child: switch (_reading) {
                      final reading? when _controller.board != null => TheoryCardOverlay(
                          key: const ValueKey<String>(CourseScreen.cardKey),
                          onClose: _closeCard,
                          child: TheoryCardPreview(
                            key: ValueKey<int>(reading.step.id),
                            step: reading.step,
                            service: widget.service,
                            keptCard: _controller.keptCard,
                            learningLanguage: _controller.board?.learningLanguage,
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
                  // The lesson over the board, as on the Learn tab.
                  if (_lesson.onScreen)
                    overlayDismissScope(
                      enabled: true,
                      onDismiss: () => unawaited(_leave()),
                      child: Material(
                        key: const ValueKey<String>(CourseScreen.lessonKey),
                        color: Theme.of(context).colorScheme.surface,
                        // Its buttons stay above Apple's floating tab bar.
                        child: ClearOfBottomBar(
                          child: CourseLessonView(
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
    final learning = _user?.langLearning?.trim().toLowerCase();
    final hasPair = (learning ?? '').isNotEmpty && (_user?.langNative ?? '').trim().isNotEmpty;
    final board = _controller.board;
    final online = context.watch<ConnectivityProvider>().isOnline;
    final greeting = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: HubGreeting(
            languageCode: learning,
            subtitle: courseHubIntroSubtitle(l10n, _learningLanguageName(context, learning)),
          ),
        ),
        const OfflineNote(),
      ],
    );
    Widget alone(Widget child) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [greeting, Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), child: child)],
        );
    if (_user == null) return alone(const SizedBox.shrink());
    if (!hasPair) {
      return alone(_CourseNote(
        key: const ValueKey<String>(CourseScreen.noPairKey),
        icon: Icons.translate_rounded,
        text: l10n.authSelectNativeAndLearningLanguage,
      ));
    }
    if (online ? board == null && _controller.failed : _controller.needsApi) {
      return alone(_CourseNote(
        key: const ValueKey<String>(CourseScreen.failedKey),
        icon: Icons.cloud_off_rounded,
        text: online ? l10n.courseBoardLoadFailed : l10n.needsConnection,
        // Offline there is nothing to retry: the board loads once the connection is back.
        action: online
            ? OutlinedButton(onPressed: () => unawaited(_controller.refresh()), child: Text(l10n.commonRetry))
            : null,
      ));
    }
    if (board == null) return alone(const LearnHubLoadingPlaceholder(stripHeight: CoursePathStrip.height));
    if (_controller.isEmpty) {
      return alone(_CourseNote(
        key: const ValueKey<String>(CourseScreen.preparingKey),
        icon: Icons.construction_rounded,
        text: l10n.courseBoardPreparing,
      ));
    }
    final path = _controller.path;
    final strip = courseStripWindow(path);
    final ahead = path.beforePremium;
    final idle = !_lesson.onScreen;
    final counts = _counts;
    return LearnHubLayout(
      header: greeting,
      sessionCards: PremiumNextLine.under(
        strip == null
            ? CourseLessonStartCard(
                counts: counts,
                starting: _lesson.starting,
                refreshing: beforeStart != null,
                onStart: idle ? _startFromCard : null,
              )
            : CoursePathStrip(
                window: strip,
                isLocked: path.isLocked,
                counts: counts,
                starting: _lesson.starting,
                refreshing: beforeStart != null,
                onTap: idle ? _openBoard : null,
                onStart: idle ? _startFromCard : null,
              ),
        done: ahead?.done ?? 0,
        total: ahead?.total ?? 0,
        pack: ahead?.level ?? '',
        next: ahead?.next ?? '',
        onTap: () => unawaited(_showPremium('theory_next', ahead?.next)),
      ),
      chart: LeitnerDistributionCard(
        distribution: courseLeitnerDistribution(board, path: _controller.path, where: _where),
        userId: _user?.id ?? 0,
        onBinTap: idle ? _openBin : null,
        countsRefreshing: reloadsAfterLesson,
      ),
      chartAction: HeaderChipButton(
        key: CourseScreen.filterButtonKey,
        icon: Icons.filter_list,
        tooltip: l10n.filterFiltersTitle,
        onPressed: idle ? _openFilter : null,
        size: 30,
        badge: _filter.isActive,
      ),
      footer: const [SizedBox(height: LearnHubLayout.bottomGap)],
    );
  }
}

/// A quiet, static note in place of the board: the course is being prepared, or did not load.
class _CourseNote extends StatelessWidget {
  const _CourseNote({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}
