import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_next_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_practice_route.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

typedef GrammarPracticeSessionLoader = Future<GrammarPracticeSession> Function(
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
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ValueChanged<bool>? onFavoriteChanged;
  final GrammarPracticeSessionLoader? sessionLoader;
  final ValueChanged<List<GrammarArticleQuizQuestion>>? onOpenPractice;

  @override
  State<GrammarArticlePracticeFooter> createState() =>
      _GrammarArticlePracticeFooterState();
}

class _GrammarArticlePracticeFooterState
    extends State<GrammarArticlePracticeFooter> {
  var _busy = false;

  Future<void> _onPractice() async {
    if (_busy) return;
    final catalogId = widget.article.id;
    if (catalogId <= 0) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      final session = widget.sessionLoader != null
          ? await widget.sessionLoader!(catalogId)
          : await GrammarCatalogService.startPracticeSession(catalogId);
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
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.article.hasBody) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: ExerciseNextButton(
          key: const ValueKey<String>('grammar-article-practice'),
          onPressed: _busy ? null : _onPractice,
          label: l10n.courseCategoryPractice,
          icon: Icons.fitness_center_outlined,
        ),
      ),
    );
  }
}
