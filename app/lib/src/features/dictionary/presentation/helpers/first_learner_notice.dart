import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/dictionary/data/first_learner_service.dart';
import 'package:archipelago/src/features/dictionary/domain/first_learner_status.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Tells the first user of a language (or language pair) why a card has no
/// translation, or no breakdown on its back: the nightly jobs make them for
/// the languages and pairs users have (api `crons.yaml`), so nothing is there
/// for a language nobody had before. Most languages miss lemmas on many
/// cards, so a gap alone says nothing: the API says whether the user is the
/// first (GET /users/me/first-learner), asked when a gap first shows.
///
/// A toast at the bottom, once per language and once per pair while the app
/// runs, and only for the signed-in user's own native and learning language.
class FirstLearnerNotice {
  FirstLearnerNotice._();

  static const Duration _duration = Duration(seconds: 5);

  /// Gaps already handled (shown, or the user was not the first).
  static final Set<String> _handled = <String>{};

  /// The API's answer per native|learning pair.
  static final Map<String, Future<FirstLearnerStatus>> _status = {};

  @visibleForTesting
  static Future<FirstLearnerStatus> Function() fetch = FirstLearnerService.get;

  @visibleForTesting
  static void reset() {
    _handled.clear();
    _status.clear();
    fetch = FirstLearnerService.get;
  }

  /// A card shows no lemma in [languageCode].
  static void missingTranslation(BuildContext context, String languageCode) {
    final user = context.read<AuthProvider?>()?.currentUser;
    if (user == null) return;
    final native = _norm(user.langNative);
    final learning = _norm(user.langLearning);
    final code = _norm(languageCode);
    if (code.isEmpty || (code != native && code != learning)) return;
    if (!_handled.add('lang:$native|$learning:$code')) return;
    _showIf(
      context,
      native: native,
      learning: learning,
      isFirst: (status) => status.languages.contains(code),
      message: (l10n) =>
          l10n.firstLearnerTranslationsOvernight(_name(context, code)),
    );
  }

  /// A turned card has no breakdown of its [learningLanguageCode] lemma in
  /// the user's native language.
  static void missingBreakdown(
    BuildContext context,
    String learningLanguageCode,
  ) {
    final user = context.read<AuthProvider?>()?.currentUser;
    if (user == null) return;
    final native = _norm(user.langNative);
    final learning = _norm(user.langLearning);
    if (native.isEmpty || learning.isEmpty || native == learning) return;
    if (_norm(learningLanguageCode) != learning) return;
    if (!_handled.add('pair:$native|$learning')) return;
    _showIf(
      context,
      native: native,
      learning: learning,
      isFirst: (status) => status.pair,
      message: (l10n) => l10n.firstLearnerBreakdownsOvernight(
        _name(context, learning),
        _name(context, native),
      ),
    );
  }

  static String _norm(String? code) => (code ?? '').trim().toLowerCase();

  /// Asks the API (once per pair) and shows the toast when the user is the
  /// first. Callers may be building: the toast always comes after an await.
  static Future<void> _showIf(
    BuildContext context, {
    required String native,
    required String learning,
    required bool Function(FirstLearnerStatus status) isFirst,
    required String Function(AppLocalizations l10n) message,
  }) async {
    final key = '$native|$learning';
    final FirstLearnerStatus status;
    try {
      status = await (_status[key] ??= fetch());
    } catch (_) {
      _status.remove(key);
      return;
    }
    if (!isFirst(status) || !context.mounted) return;
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    AppSnackbar.showNeutral(context, message(l10n), duration: _duration);
  }

  static String _name(BuildContext context, String code) {
    final languages =
        context.read<LanguagesProvider?>()?.languages ?? const [];
    for (final language in languages) {
      if (language.code.toLowerCase() == code) {
        return getLanguageDisplayName(context, language);
      }
    }
    return code.toUpperCase();
  }
}
