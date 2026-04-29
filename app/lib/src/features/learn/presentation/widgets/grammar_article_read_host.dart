import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

typedef GrammarArticleReadCallback = Future<void> Function({
  required int grammarArticleId,
});

/// Calls [GrammarCatalogService.readingStart] after mount and [readingStop] on dispose
/// or when the app goes to background (paused / detached).
class GrammarArticleReadHost extends StatefulWidget {
  const GrammarArticleReadHost({
    super.key,
    required this.grammarArticleId,
    required this.child,
    this.onReadingStopped,
    this.readingStart,
    this.readingStop,
  });

  final int grammarArticleId;
  final Widget child;
  final VoidCallback? onReadingStopped;
  final GrammarArticleReadCallback? readingStart;
  final GrammarArticleReadCallback? readingStop;

  @override
  State<GrammarArticleReadHost> createState() => _GrammarArticleReadHostState();
}

class _GrammarArticleReadHostState extends State<GrammarArticleReadHost>
    with WidgetsBindingObserver {
  int _lifecycleToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _startReading(widget.grammarArticleId);
    });
  }

  @override
  void didUpdateWidget(covariant GrammarArticleReadHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.grammarArticleId == widget.grammarArticleId) return;

    final token = ++_lifecycleToken;
    final nextArticleId = widget.grammarArticleId;
    unawaited(
      _stopAndNotify(oldWidget.grammarArticleId).then((_) {
        if (!mounted || token != _lifecycleToken) return;
        _startReading(nextArticleId);
      }),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycleToken++;
    unawaited(_stopAndNotify());
    super.dispose();
  }

  Future<void> _startReading(int grammarArticleId) {
    final start = widget.readingStart ?? GrammarCatalogService.readingStart;
    return start(grammarArticleId: grammarArticleId);
  }

  Future<void> _stopReading(int grammarArticleId) {
    final stop = widget.readingStop ?? GrammarCatalogService.readingStop;
    return stop(grammarArticleId: grammarArticleId);
  }

  Future<void> _stopAndNotify([int? grammarArticleId]) async {
    await _stopReading(grammarArticleId ?? widget.grammarArticleId);
    widget.onReadingStopped?.call();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      unawaited(
        _stopReading(widget.grammarArticleId),
      );
    } else if (state == AppLifecycleState.resumed) {
      unawaited(
        _startReading(widget.grammarArticleId),
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
