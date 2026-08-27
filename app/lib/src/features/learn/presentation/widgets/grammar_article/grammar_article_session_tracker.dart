import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article/grammar_article_quiz.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

typedef GrammarArticleSessionHook = Future<void> Function({
  required int grammarArticleId,
  required bool creditReadSeconds,
});

/// Catalog id used for reading start/stop. Course practice uses `article.id == 0`
/// and falls back to the first question's catalog.
int grammarArticleSessionCatalogId({
  required int articleId,
  List<GrammarArticleQuizQuestion> questions = const [],
}) {
  if (articleId > 0) return articleId;
  for (final question in questions) {
    if (question.grammarCatalogId > 0) return question.grammarCatalogId;
  }
  return 0;
}

/// Starts and stops a grammar foreground session for the lifetime of [child].
class GrammarArticleSessionTracker extends StatefulWidget {
  const GrammarArticleSessionTracker({
    super.key,
    required this.articleId,
    required this.creditReadSeconds,
    required this.child,
    this.questions = const [],
    this.startReading,
    this.stopReading,
  });

  final int articleId;
  final List<GrammarArticleQuizQuestion> questions;
  final bool creditReadSeconds;
  final Widget child;
  final GrammarArticleSessionHook? startReading;
  final GrammarArticleSessionHook? stopReading;

  /// Test hooks so widget tests do not hit the network.
  static GrammarArticleSessionHook? debugStartReading;
  static GrammarArticleSessionHook? debugStopReading;

  @override
  State<GrammarArticleSessionTracker> createState() =>
      _GrammarArticleSessionTrackerState();
}

class _GrammarArticleSessionTrackerState
    extends State<GrammarArticleSessionTracker> with WidgetsBindingObserver {
  LessonCompletionNotifier? _notifier;
  var _open = false;
  int _openCatalogId = 0;
  Future<void> _queue = Future<void>.value();

  int get _catalogId => grammarArticleSessionCatalogId(
        articleId: widget.articleId,
        questions: widget.questions,
      );

  GrammarArticleSessionHook get _startHook =>
      widget.startReading ??
      GrammarArticleSessionTracker.debugStartReading ??
      GrammarCatalogService.startArticleReading;

  GrammarArticleSessionHook get _stopHook =>
      widget.stopReading ??
      GrammarArticleSessionTracker.debugStopReading ??
      GrammarCatalogService.stopArticleReading;

  void _enqueue(Future<void> Function() work) {
    _queue = _queue.then((_) => work()).catchError((_) {});
  }

  void _start() {
    _enqueue(() async {
      if (_open) return;
      final catalogId = _catalogId;
      if (catalogId <= 0) return;
      _open = true;
      _openCatalogId = catalogId;
      await _startHook(
        grammarArticleId: catalogId,
        creditReadSeconds: widget.creditReadSeconds,
      );
    });
  }

  void _stop({required bool notify}) {
    _enqueue(() async {
      if (!_open) return;
      _open = false;
      final catalogId = _openCatalogId;
      _openCatalogId = 0;
      if (catalogId <= 0) return;
      await _stopHook(
        grammarArticleId: catalogId,
        creditReadSeconds: widget.creditReadSeconds,
      );
      if (notify) {
        _notifier?.notifyLessonCompleted();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    try {
      _notifier = Provider.of<LessonCompletionNotifier>(context, listen: false);
    } on ProviderNotFoundException {
      _notifier = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
      return;
    }
    _stop(notify: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop(notify: true);
    unawaited(_queue);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
