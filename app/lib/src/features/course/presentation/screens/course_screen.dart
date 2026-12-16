import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/course_lesson_plan.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_lesson_controller.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/course/presentation/screens/theory_card_preview_page.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_level_path_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_loading_placeholder.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_stop_sheet.dart';
import 'package:archipelago/src/features/course/presentation/widgets/course_lesson_start_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/lesson/course_lesson_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leave_lesson_dialog.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Bottom-nav Course tab: the theory cards of the learner's language pair as a goose board per
/// CEFR level (category stops, practice stops between them), and the lesson start of
/// the Learn tab (New, Review, Practice). A lesson runs here in the Learn tab's lesson widgets; a
/// learn stop lists its cards to read, a practice stop starts a practice of its cards.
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

  @override
  State<CourseScreen> createState() => CourseScreenState();
}

class CourseScreenState extends State<CourseScreen> {
  final ScrollController _scrollController = ScrollController();
  late final CourseController _controller = CourseController(service: widget.service);
  late final AuthProvider _auth;
  late final CourseLessonController _lesson = CourseLessonController(auth: _auth, service: widget.service);

  /// Whose lesson is on screen: `user|native|learning`. Another user or pair ends it.
  String? _lessonOwner;

  /// The board reloading after a lesson; a new lesson starts once it has.
  Future<void>? _afterLesson;

  /// The course was reset while the tab was away: the next [_resume] loads the board as a new one.
  bool _restartOnResume = false;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _auth.addListener(_syncPair);
    CourseResetSignal.instance.addListener(_onCourseReset);
    scheduleMicrotask(_syncPair);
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
    unawaited(_controller.resume(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
      restart: fresh,
    ));
  }

  @override
  void dispose() {
    _auth.removeListener(_syncPair);
    CourseResetSignal.instance.removeListener(_onCourseReset);
    _lesson.dispose();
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
    unawaited(_controller.setPair(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  /// Scrolls the course back to the start when the Course tab is reselected.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  static String? _owner(User? user) => user == null ? null : '${user.id}|${user.langNative}|${user.langLearning}';

  /// A card of a stop: the card to read.
  void _open(CourseStep step) => unawaited(showTheoryCardPreview(
        context,
        step,
        service: widget.service,
        learningLanguage: _controller.board?.learningLanguage,
      ));

  /// A stop of the board (never one after the current stop: the board keeps those locked): a
  /// learn stop lists its cards (with Learn on the stop to go to next); a practice stop starts its
  /// next practice lesson (3 or 4 of its cards).
  void _openStop(CourseStop stop) {
    if (stop.isPractice) {
      if (!_lesson.onScreen) unawaited(_start(CourseLessonKind.practice, practiceCardIds: stop.practiceLessonIds()));
      return;
    }
    final current = stop.key == _controller.currentStop?.key;
    unawaited(showCourseStopSheet(
      context,
      stop: stop,
      onOpenCard: _open,
      onLearn: current && !_lesson.onScreen ? () => unawaited(_start(CourseLessonKind.learn)) : null,
    ));
  }

  /// The stop to go to next: its practice, or its New lesson.
  void _continue() {
    final practice = _controller.path.practiceCardIds;
    unawaited(practice.isEmpty
        ? _start(CourseLessonKind.learn)
        : _start(CourseLessonKind.practice, practiceCardIds: practice));
  }

  /// A lesson of the start card: its Practice is the current practice stop's when there is one.
  void _startFromCard(CourseLessonKind kind) {
    if (kind == CourseLessonKind.practice && _controller.path.practiceCardIds.isNotEmpty) {
      _continue();
      return;
    }
    unawaited(_start(kind));
  }

  CourseLessonCounts get _counts => CourseLessonCounts.of(_controller.levels, path: _controller.path);

  Future<void> _start(CourseLessonKind kind, {List<int>? practiceCardIds}) async {
    final pending = _afterLesson;
    if (pending != null) await pending;
    final board = _controller.board;
    if (!mounted || board == null || _user == null) return;
    final counts = _counts;
    final owner = _owner(_user);
    final result = await _lesson.start(
      kind,
      nativeLanguage: board.nativeLanguage,
      learningLanguage: board.learningLanguage,
      counts: counts,
      practiceCardIds: practiceCardIds,
    );
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    switch (result) {
      case CourseLessonStart.started:
        _lessonOwner = owner;
      case CourseLessonStart.nothingToAsk:
        AppSnackbar.showNeutral(context, switch (kind) {
          CourseLessonKind.learn => switch (counts.newBlocked) {
              CourseNewBlocked.comingSoon => l10n.courseLessonNewComingSoon,
              CourseNewBlocked.practiceFirst => l10n.courseLessonNewPracticeFirst,
              _ => l10n.courseLessonNewAllInDeck,
            },
          CourseLessonKind.review => l10n.courseReviewNothingDue,
          CourseLessonKind.practice => l10n.courseLessonPracticeEmpty,
        });
        unawaited(_controller.refresh()); // the board said otherwise: it is out of date
      case CourseLessonStart.failed:
        AppSnackbar.showWarning(context, l10n.courseLessonLoadFailed);
      case CourseLessonStart.busy:
        break;
    }
  }

  /// The last exercise is done: the report, while the lesson goes out.
  void _finish() {
    _lesson.finish();
    unawaited(_tellWhenRecorded(_lesson.recorded));
  }

  /// Profile's activity follows Course lessons as it follows Learn lessons.
  Future<bool> _tellWhenRecorded(Future<bool> recorded) async {
    final completions = Provider.of<LessonCompletionNotifier?>(context, listen: false);
    final sent = await recorded;
    if (sent) completions?.notifyLessonCompleted();
    return sent;
  }

  void _reportDone() {
    final recorded = _lesson.recorded;
    _lesson.closeReport();
    _refreshBoardAfter(recorded);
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
    _refreshBoardAfter(_tellWhenRecorded(_lesson.leave(save: true)));
  }

  /// Reloads the board once [recorded] went out (the bins moved).
  void _refreshBoardAfter(Future<bool> recorded) {
    late final Future<void> run;
    run = () async {
      try {
        await recorded;
        await _controller.refresh();
      } finally {
        if (identical(_afterLesson, run)) _afterLesson = null;
        if (mounted) setState(() {});
      }
    }();
    setState(() {
      _afterLesson = run;
    });
  }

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
              listenable: Listenable.merge([_controller, _auth, _lesson]),
              builder: (context, _) => Stack(
                fit: StackFit.expand,
                children: [
                  AppRefreshIndicator(
                    onRefresh: _controller.refresh,
                    child: ListView(
                      key: const ValueKey<String>(CourseScreen.listKey),
                      controller: _scrollController,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: _children(context, l10n),
                    ),
                  ),
                  // The lesson over the board, as on the Learn tab.
                  if (_lesson.onScreen)
                    overlayDismissScope(
                      enabled: true,
                      onDismiss: () => unawaited(_leave()),
                      child: Material(
                        key: const ValueKey<String>(CourseScreen.lessonKey),
                        color: Theme.of(context).colorScheme.surface,
                        child: CourseLessonView(
                          controller: _lesson,
                          onFinish: _finish,
                          onDismiss: () => unawaited(_leave()),
                          onReportDone: _reportDone,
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

  List<Widget> _children(BuildContext context, AppLocalizations l10n) {
    final learning = _user?.langLearning?.trim().toLowerCase();
    final hasPair = (learning ?? '').isNotEmpty && (_user?.langNative ?? '').trim().isNotEmpty;
    final board = _controller.board;
    return [
      HubGreeting(
        languageCode: learning,
        subtitle: courseHubIntroSubtitle(l10n, _learningLanguageName(context, learning)),
      ),
      const SizedBox(height: 16),
      if (_user == null)
        const SizedBox.shrink()
      else if (!hasPair)
        _CourseNote(
          key: const ValueKey<String>(CourseScreen.noPairKey),
          icon: Icons.translate_rounded,
          text: l10n.authSelectNativeAndLearningLanguage,
        )
      else if (board == null && _controller.failed)
        _CourseNote(
          key: const ValueKey<String>(CourseScreen.failedKey),
          icon: Icons.cloud_off_rounded,
          text: l10n.courseBoardLoadFailed,
          action: OutlinedButton(
            onPressed: () => unawaited(_controller.refresh()),
            child: Text(l10n.commonRetry),
          ),
        )
      else if (board == null)
        const CourseLoadingPlaceholder()
      else if (_controller.isEmpty)
        _CourseNote(
          key: const ValueKey<String>(CourseScreen.preparingKey),
          icon: Icons.construction_rounded,
          text: l10n.courseBoardPreparing,
        )
      else ...[
        CourseLessonStartCard(
          counts: _counts,
          starting: _lesson.starting,
          refreshing: _afterLesson != null,
          onStart: _lesson.onScreen ? null : _startFromCard,
        ),
        CoursePathSubtitle(label: l10n.coursePathTitle),
        CourseLevelPathCard(
          levels: _controller.levels,
          path: _controller.path,
          selectedCefr: _controller.selectedCefr,
          onSelectedCefr: _controller.selectLevel,
          onOpen: _openStop,
          onContinue: _lesson.onScreen ? null : _continue,
        ),
      ],
    ];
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
