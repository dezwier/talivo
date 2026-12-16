import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_card_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Opens theory card [cardId] on a page of its own, recording every answer as its own lesson
/// (offline-safe, through the lesson outbox). Completes once the page closed and its answers were
/// sent (or, offline, kept in the outbox): true when anything was recorded, so the board can
/// refresh and show them.
Future<bool> showTheoryCard(
  BuildContext context,
  int cardId, {
  CourseService service = const CourseService(),
}) async {
  final user = context.read<AuthProvider>().currentUser;
  final controller = CourseCardController.recordingLessons(
    userId: user?.id,
    nativeLanguage: user?.langNative,
    service: service,
  );
  unawaited(controller.open(cardId));
  await Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (context) => TheoryCardPage(controller: controller)),
  );
  // A Continue tapped right after Add: the board must not reload before the API has the answer.
  await controller.recorded;
  final answered = controller.answers.isNotEmpty;
  controller.dispose();
  return answered;
}

/// A page with one card: a close button and the [TheoryCardFlow].
class TheoryCardPage extends StatelessWidget {
  const TheoryCardPage({super.key, required this.controller});

  final CourseCardController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: const CloseButton()),
      body: SafeArea(
        top: false,
        child: TheoryCardFlow(controller: controller, onDone: () => Navigator.of(context).maybePop()),
      ),
    );
  }
}

/// One theory card through its sides, driven by [controller]: the front with "Add to my cards"
/// for a new card (then its question as practice), or the question first for a card in the deck
/// (then its explanation and the front). [onDone] adds a Continue button once the card is done.
class TheoryCardFlow extends StatelessWidget {
  const TheoryCardFlow({super.key, required this.controller, this.onDone});

  final CourseCardController controller;
  final VoidCallback? onDone;

  static const loadingKey = 'theory-card-loading';
  static const unavailableKey = 'theory-card-unavailable';
  static const failedKey = 'theory-card-failed';
  static const addKey = 'theory-card-add';
  static const addedKey = 'theory-card-added';
  static const practiceKey = 'theory-card-practice';
  static const skipKey = 'theory-card-skip';
  static const doneKey = 'theory-card-done';

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final card = controller.card;
    return switch (controller.stage) {
      TheoryCardStage.loading => const _LoadingCard(),
      TheoryCardStage.unavailable => _Message(
          key: const ValueKey<String>(unavailableKey),
          icon: Icons.hourglass_empty_rounded,
          text: AppLocalizations.of(context)!.theoryCardComingSoon,
        ),
      TheoryCardStage.failed => _Message(
          key: const ValueKey<String>(failedKey),
          icon: Icons.cloud_off_rounded,
          text: AppLocalizations.of(context)!.theoryCardLoadFailed,
          action: OutlinedButton(
            onPressed: () => unawaited(controller.retry()),
            child: Text(AppLocalizations.of(context)!.commonRetry),
          ),
        ),
      _ when card == null => const SizedBox.shrink(),
      _ => _card(context, card),
    };
  }

  Widget _card(BuildContext context, TheoryCard card) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final stage = controller.stage;
    final question = card.question;
    final showQuestion = question != null && (stage == TheoryCardStage.question || stage == TheoryCardStage.answered);
    final showFront = stage != TheoryCardStage.question;
    final done = stage == TheoryCardStage.answered || (stage == TheoryCardStage.front && !controller.canAdd);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showQuestion && controller.practicing)
          Padding(
            key: const ValueKey<String>(practiceKey),
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              l10n.theoryCardPractice,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        if (showQuestion)
          TheoryQuestionView(
            key: ValueKey<String>('theory-question-${card.id}-${question.id}'),
            question: question,
            answered: stage == TheoryCardStage.answered,
            onAnswered: (result) => unawaited(controller.answer(result)),
          ),
        if (showQuestion && stage == TheoryCardStage.question && controller.practicing)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Center(
              child: TextButton(
                key: const ValueKey<String>(skipKey),
                onPressed: controller.skipPractice,
                child: Text(l10n.theoryCardSkip),
              ),
            ),
          ),
        if (showQuestion && showFront) const SizedBox(height: 20),
        if (showFront) TheoryCardFront(key: ValueKey<String>('theory-front-${card.id}'), card: card),
        if (showFront && controller.canAdd) ...[
          const SizedBox(height: 16),
          Center(
            child: FilledButton.icon(
              key: const ValueKey<String>(addKey),
              onPressed: () => unawaited(controller.addToDeck()),
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.theoryCardAdd),
            ),
          ),
        ],
        if (showFront && controller.added && !controller.canAdd) ...[
          const SizedBox(height: 12),
          Row(
            key: const ValueKey<String>(addedKey),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.check_circle_rounded, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Text(l10n.theoryCardAdded, style: theme.textTheme.labelLarge),
            ],
          ),
        ],
        if (done && onDone != null) ...[
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              key: const ValueKey<String>(doneKey),
              onPressed: onDone,
              child: Text(l10n.commonContinueButton),
            ),
          ),
        ],
      ],
    );
  }
}

/// The front's size while the card loads: the image band, a title and two lines of rule.
class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey<String>(TheoryCardFlow.loadingKey),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: TheoryCardFront.maxWidth),
        child: LearnPulsingPlaceholder(
          builder: (context, fill) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                child: AspectRatio(
                  aspectRatio: TheoryCardFront.imageAspect,
                  child: ColoredBox(color: fill),
                ),
              ),
              const SizedBox(height: 14),
              learnPlaceholderBone(fill, width: 180, height: 20),
              const SizedBox(height: 10),
              learnPlaceholderBone(fill, width: double.infinity, height: 12),
              const SizedBox(height: 6),
              learnPlaceholderBone(fill, width: 220, height: 12),
              const SizedBox(height: 14),
              learnPlaceholderBone(fill, width: double.infinity, height: 56, radius: 10),
            ],
          ),
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({super.key, required this.icon, required this.text, this.action});

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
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
