import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Wraps the Generate button of a missing lemma: once the user sees it, a
/// toast at the bottom says the translations come overnight (the nightly jobs
/// make them, api `crons.yaml`). Only the button counts, wherever it shows.
///
/// Once per language and topic, not per card; signing in, changing languages
/// ([languagesChanged]) and restarting the app start over.
class MissingLemmaNotice extends StatefulWidget {
  const MissingLemmaNotice({
    super.key,
    required this.languageCode,
    required this.topicIds,
    required this.child,
    this.enabled = true,
  });

  final String languageCode;

  /// The card's topics; a topic not told about yet gets its own toast.
  final Set<int> topicIds;

  /// False while the button may be about to go (a page from the cache, whose
  /// lemmas may have been made since).
  final bool enabled;

  final Widget child;

  /// The user changed a language: the next Generate button seen tells again.
  static void languagesChanged() => _told.clear();

  static const Duration checkInterval = Duration(milliseconds: 400);
  static const Duration _duration = Duration(seconds: 5);

  static (int, int)? _toldUser;
  static final Set<String> _told = <String>{};

  @override
  State<MissingLemmaNotice> createState() => _MissingLemmaNoticeState();
}

class _MissingLemmaNoticeState extends State<MissingLemmaNotice> {
  Timer? _timer;
  bool _seenOnce = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(MissingLemmaNotice.checkInterval, (_) => _check());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Tells once the button was on screen at two checks in a row, so one that
  /// only flashes by does not count.
  void _check() {
    final seen = widget.enabled && _isOnScreen();
    if (!seen || !_seenOnce) {
      _seenOnce = seen;
      return;
    }
    _timer?.cancel();
    _tell();
  }

  /// Whether a tap would reach the button: not scrolled away, on a hidden tab
  /// or the card's other side, nor under a drawer or dialog.
  bool _isOnScreen() {
    if (!TickerMode.getNotifier(context).value) return false;
    final lifecycle = SchedulerBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      result,
      box.localToGlobal(box.size.center(Offset.zero)),
      View.of(context).viewId,
    );
    return result.path.any((entry) => identical(entry.target, box));
  }

  void _tell() {
    final user = context.read<AuthProvider?>()?.userDataKey;
    if (user == null) return;
    if (user != MissingLemmaNotice._toldUser) {
      MissingLemmaNotice._toldUser = user;
      MissingLemmaNotice._told.clear();
    }
    final code = widget.languageCode.trim().toLowerCase();
    final keys = widget.topicIds.isEmpty
        ? {code}
        : {for (final id in widget.topicIds) '$code:$id'};
    final told = keys.any(MissingLemmaNotice._told.contains);
    MissingLemmaNotice._told.addAll(keys);
    final l10n = AppLocalizations.of(context);
    if (told || l10n == null) return;
    AppSnackbar.showNeutral(
      context,
      l10n.firstLearnerTranslationsOvernight(_languageName(code)),
      duration: MissingLemmaNotice._duration,
    );
  }

  String _languageName(String code) {
    final languages =
        context.read<LanguagesProvider?>()?.languages ?? const [];
    for (final language in languages) {
      if (language.code.toLowerCase() == code) {
        return getLanguageDisplayName(context, language);
      }
    }
    return code.toUpperCase();
  }

  @override
  Widget build(BuildContext context) => MetaData(
        // In the hit-test path without taking the tap from the card.
        behavior: HitTestBehavior.translucent,
        child: widget.child,
      );
}
