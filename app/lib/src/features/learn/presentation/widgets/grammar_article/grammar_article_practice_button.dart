import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_practice_route.dart';
import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

typedef GrammarPracticeSessionLoader = Future<GrammarPracticeSession> Function(
  int grammarCatalogId,
);

typedef GrammarArticleRegenerator = Future<GrammarArticle> Function(
  int grammarCatalogId,
);

typedef GrammarPracticeTopUpLoader = Future<GrammarPracticeSession> Function(
  int grammarCatalogId,
);

/// Sticky Practice action for the full-article screen (catalog / favorites).
class GrammarArticlePracticeFooter extends StatefulWidget {
  const GrammarArticlePracticeFooter({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    this.onFavoriteChanged,
    this.sessionLoader,
    this.onOpenPractice,
    this.showAdminActions = false,
    this.articleRegenerator,
    this.practiceTopUpLoader,
    this.onArticleRegenerated,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ValueChanged<bool>? onFavoriteChanged;
  final GrammarPracticeSessionLoader? sessionLoader;
  final ValueChanged<List<GrammarArticleQuizQuestion>>? onOpenPractice;
  final bool showAdminActions;
  final GrammarArticleRegenerator? articleRegenerator;
  final GrammarPracticeTopUpLoader? practiceTopUpLoader;
  final ValueChanged<GrammarArticle>? onArticleRegenerated;

  @override
  State<GrammarArticlePracticeFooter> createState() =>
      _GrammarArticlePracticeFooterState();
}

class _GrammarArticlePracticeFooterState
    extends State<GrammarArticlePracticeFooter> {
  var _busy = false;

  Future<void> _runGuarded(Future<void> Function() action) async {
    if (_busy) return;
    final catalogId = widget.article.id;
    if (catalogId <= 0) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onPractice() async {
    await _runGuarded(() async {
      final l10n = AppLocalizations.of(context)!;
      try {
        final session = widget.sessionLoader != null
            ? await widget.sessionLoader!(widget.article.id)
            : await GrammarCatalogService.startPracticeSession(widget.article.id);
        if (!mounted) return;
        if (session.isReady) {
          final openPractice = widget.onOpenPractice;
          if (openPractice != null) {
            openPractice(session.questions);
            return;
          }
          openGrammarArticlePracticeLesson(
            context: context,
            article: widget.article,
            feature: widget.feature,
            taggedLemmas: widget.taggedLemmas,
            learningLanguageCode: widget.learningLanguageCode,
            nativeLanguageCode: widget.nativeLanguageCode,
            questions: session.questions,
            onFavoriteChanged: widget.onFavoriteChanged,
          );
          return;
        }
        if (session.isExhausted) {
          AppSnackbar.showNeutral(context, l10n.grammarArticlePracticeExhausted);
          return;
        }
        AppSnackbar.showNeutral(context, l10n.grammarArticlePracticeGenerating);
      } on AuthenticationException {
        if (!mounted) return;
        AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      } on ApiException catch (e) {
        if (!mounted) return;
        AppSnackbar.showError(context, e.message);
      } catch (_) {
        if (!mounted) return;
        AppSnackbar.showError(context, l10n.offlineReconnectAndRetry);
      }
    });
  }

  Future<void> _onRegenerateArticle() async {
    await _runGuarded(() async {
      final l10n = AppLocalizations.of(context)!;
      try {
        final regenerated = widget.articleRegenerator != null
            ? await widget.articleRegenerator!(widget.article.id)
            : await GrammarCatalogService.regenerateArticle(widget.article.id);
        if (!mounted) return;
        widget.onArticleRegenerated?.call(regenerated);
        AppSnackbar.showNeutral(context, l10n.grammarArticleAdminRegenerated);
      } on AuthenticationException {
        if (!mounted) return;
        AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      } on ApiException catch (e) {
        if (!mounted) return;
        AppSnackbar.showError(context, e.message);
      } catch (_) {
        if (!mounted) return;
        AppSnackbar.showError(context, l10n.offlineReconnectAndRetry);
      }
    });
  }

  Future<void> _onGenerateMoreQuestions() async {
    await _runGuarded(() async {
      final l10n = AppLocalizations.of(context)!;
      try {
        final session = widget.practiceTopUpLoader != null
            ? await widget.practiceTopUpLoader!(widget.article.id)
            : await GrammarCatalogService.generatePracticeQuestions(
                widget.article.id,
              );
        if (!mounted) return;
        if (session.isExhausted) {
          AppSnackbar.showNeutral(
            context,
            l10n.grammarArticleAdminQuestionsExhausted,
          );
          return;
        }
        AppSnackbar.showNeutral(context, l10n.grammarArticlePracticeGenerating);
      } on AuthenticationException {
        if (!mounted) return;
        AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      } on ApiException catch (e) {
        if (!mounted) return;
        AppSnackbar.showError(context, e.message);
      } catch (_) {
        if (!mounted) return;
        AppSnackbar.showError(context, l10n.offlineReconnectAndRetry);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.article.hasBody) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final isAdmin = widget.showAdminActions &&
        context.select<AuthProvider, bool>(
          (auth) => auth.currentUser?.isAdmin ?? false,
        );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Row(
          children: [
            if (isAdmin) ...[
              _AdminFooterIconButton(
                key: const ValueKey<String>('grammar-article-admin-regenerate'),
                icon: Icons.autorenew,
                tooltip: l10n.grammarArticleAdminRegenerate,
                onPressed: _busy ? null : _onRegenerateArticle,
              ),
              const SizedBox(width: 8),
              _AdminFooterIconButton(
                key: const ValueKey<String>(
                  'grammar-article-admin-more-questions',
                ),
                icon: Icons.quiz_outlined,
                tooltip: l10n.grammarArticleAdminMoreQuestions,
                onPressed: _busy ? null : _onGenerateMoreQuestions,
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: ExerciseNextButton(
                key: const ValueKey<String>('grammar-article-practice'),
                onPressed: _busy ? null : _onPractice,
                label: l10n.courseCategoryPractice,
                icon: Icons.fitness_center_outlined,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminFooterIconButton extends StatelessWidget {
  const _AdminFooterIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: kExerciseNextButtonHeight,
      height: kExerciseNextButtonHeight,
      child: IconButton.outlined(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon),
      ),
    );
  }
}
