import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

/// Calls [GrammarCatalogService.readingStart] after mount and [readingStop] on dispose
/// or when the app goes to background (paused / detached).
class GrammarArticleReadHost extends StatefulWidget {
  const GrammarArticleReadHost({
    super.key,
    required this.grammarArticleId,
    required this.child,
    this.onReadingStopped,
  });

  final int grammarArticleId;
  final Widget child;
  final VoidCallback? onReadingStopped;

  @override
  State<GrammarArticleReadHost> createState() => _GrammarArticleReadHostState();
}

class _GrammarArticleReadHostState extends State<GrammarArticleReadHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      GrammarCatalogService.readingStart(
        grammarArticleId: widget.grammarArticleId,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_stopAndNotify());
    super.dispose();
  }

  Future<void> _stopAndNotify() async {
    await GrammarCatalogService.readingStop(
      grammarArticleId: widget.grammarArticleId,
    );
    widget.onReadingStopped?.call();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      unawaited(
        GrammarCatalogService.readingStop(
          grammarArticleId: widget.grammarArticleId,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
