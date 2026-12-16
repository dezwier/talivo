import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_review_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_flow.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Reviews the learner's due theory cards on a page of its own. Completes when the page closes:
/// true when a lesson with answers was sent, so the board can refresh.
Future<bool> showCourseReview(
  BuildContext context, {
  required String nativeLanguage,
  required String learningLanguage,
  CourseService service = const CourseService(),
  CourseReviewSender? sender,
}) async {
  final user = context.read<AuthProvider>().currentUser;
  final controller = CourseReviewController(
    userId: user?.id,
    nativeLanguage: nativeLanguage,
    learningLanguage: learningLanguage,
    service: service,
    sender: sender,
  );
  unawaited(controller.start());
  await Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (context) => CourseReviewPage(controller: controller)),
  );
  // Left early or finished: what was answered goes out as one lesson.
  final sent = await controller.finish();
  controller.dispose();
  return sent;
}

/// The review: the due cards one by one with their question, then a short "all reviewed".
class CourseReviewPage extends StatelessWidget {
  const CourseReviewPage({super.key, required this.controller});

  final CourseReviewController controller;

  static const closeKey = 'course-review-close';
  static const emptyKey = 'course-review-empty';
  static const failedKey = 'course-review-failed';
  static const doneKey = 'course-review-done';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final showCount = controller.stage == CourseReviewStage.card && controller.total > 1;
        return Scaffold(
          appBar: AppBar(
            leading: const CloseButton(key: ValueKey<String>(closeKey)),
            title: Text(AppLocalizations.of(context)!.courseReviewTitle),
            actions: [
              if (showCount)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Center(child: Text('${controller.index + 1} / ${controller.total}')),
                ),
            ],
          ),
          body: SafeArea(top: false, child: _body(context)),
        );
      },
    );
  }

  Widget _body(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final close = Navigator.of(context).maybePop;
    return switch (controller.stage) {
      // The card controller is still loading too: the flow shows the card's skeleton.
      CourseReviewStage.loading => TheoryCardFlow(controller: controller.card),
      CourseReviewStage.card => TheoryCardFlow(
          key: ValueKey<int>(controller.index),
          controller: controller.card,
          onDone: controller.next,
        ),
      CourseReviewStage.empty => _Note(
          key: const ValueKey<String>(emptyKey),
          icon: Icons.check_circle_outline_rounded,
          text: l10n.courseReviewNothingDue,
          action: TextButton(onPressed: close, child: Text(l10n.commonContinueButton)),
        ),
      CourseReviewStage.failed => _Note(
          key: const ValueKey<String>(failedKey),
          icon: Icons.cloud_off_rounded,
          text: l10n.offlineReconnectAndRetry,
          action: OutlinedButton(
            onPressed: () => unawaited(controller.start()),
            child: Text(l10n.commonRetry),
          ),
        ),
      CourseReviewStage.done => _Note(
          key: const ValueKey<String>(doneKey),
          icon: Icons.emoji_events_outlined,
          text: l10n.courseReviewDone,
          action: FilledButton(onPressed: close, child: Text(l10n.commonContinueButton)),
        ),
    };
  }
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text, required this.action});

  final IconData icon;
  final String text;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            action,
          ],
        ),
      ),
    );
  }
}
