import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_review_controller.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_review_page.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_level_path_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_loading_placeholder.dart';
import 'package:archipelago/src/features/course/presentation/widgets/course_review_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_flow.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Bottom-nav Course tab: the theory cards of the learner's language pair as a goose board per
/// CEFR level, and a Review of the cards that are due.
class CourseScreen extends StatefulWidget {
  const CourseScreen({
    super.key,
    this.isCurrentTab = true,
    this.service = const CourseService(),
    this.reviewSender,
  });

  /// When false, the board is not loaded until the tab is first shown.
  final bool isCurrentTab;
  final CourseService service;

  /// Where a finished review goes; null: the lesson outbox.
  final CourseReviewSender? reviewSender;

  static const listKey = 'course-path-list';
  static const preparingKey = 'course-preparing';
  static const failedKey = 'course-failed';
  static const noPairKey = 'course-no-pair';

  @override
  State<CourseScreen> createState() => CourseScreenState();
}

class CourseScreenState extends State<CourseScreen> {
  final ScrollController _scrollController = ScrollController();
  late final CourseController _controller = CourseController(service: widget.service);
  late final AuthProvider _auth;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _auth.addListener(_syncPair);
    scheduleMicrotask(_syncPair);
  }

  @override
  void didUpdateWidget(covariant CourseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) scheduleMicrotask(_resume);
  }

  /// Lessons may have answered theory cards meanwhile, or the language may have changed.
  void _resume() {
    if (!mounted || !widget.isCurrentTab) return;
    final user = _user;
    unawaited(_controller.resume(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  @override
  void dispose() {
    _auth.removeListener(_syncPair);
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

  /// Profile's activity and Learn's cached workouts follow Course answers as they follow lessons.
  void _notifyAnswered() {
    Provider.of<LessonCompletionNotifier?>(context, listen: false)?.notifyLessonCompleted(fromCourse: true);
  }

  Future<void> _open(CourseStep step) async {
    final answered = await showTheoryCard(context, step.id, service: widget.service);
    if (!answered || !mounted) return;
    _notifyAnswered();
    await _controller.refresh();
  }

  Future<void> _review() async {
    final board = _controller.board;
    if (board == null) return;
    final sent = await showCourseReview(
      context,
      nativeLanguage: board.nativeLanguage,
      learningLanguage: board.learningLanguage,
      service: widget.service,
      sender: widget.reviewSender,
    );
    if (!mounted) return;
    if (sent) _notifyAnswered();
    // Also when nothing was sent: the due count then matches what the review found.
    await _controller.refresh();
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
              listenable: Listenable.merge([_controller, _auth]),
              builder: (context, _) => AppRefreshIndicator(
                onRefresh: _controller.refresh,
                child: ListView(
                  key: const ValueKey<String>(CourseScreen.listKey),
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: _children(context, l10n),
                ),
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
        CourseReviewCard(
          dueCount: _controller.dueCount,
          cefr: _controller.selectedCefr,
          onReview: () => unawaited(_review()),
        ),
        CoursePathSubtitle(label: l10n.coursePathTitle),
        CourseLevelPathCard(
          levels: _controller.levels,
          selectedCefr: _controller.selectedCefr,
          hereStepId: _controller.nextStep?.id,
          onSelectedCefr: _controller.selectLevel,
          onOpen: (step) => unawaited(_open(step)),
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
