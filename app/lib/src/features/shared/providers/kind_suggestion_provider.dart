import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/shared/data/kind_suggestion_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_suggestion.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// The signed-in user's unanswered kind suggestions. The server keeps them until answered, so
/// they are asked for on app start and sign-in too, not only when new cards are ready.
class KindSuggestionProvider extends ChangeNotifier {
  /// [fetch] and [send] replace [KindSuggestionService] in tests.
  KindSuggestionProvider(
    this._auth, {
    @visibleForTesting Future<List<KindSuggestion>> Function()? fetch,
    @visibleForTesting Future<void> Function(List<int> conceptIds, {required bool accept})? send,
  })  : _fetch = fetch ?? const KindSuggestionService().list,
        _send = send ?? const KindSuggestionService().answer {
    _auth.addListener(_onAuthChanged);
    _onAuthChanged();
  }

  final AuthProvider _auth;
  final Future<List<KindSuggestion>> Function() _fetch;
  final Future<void> Function(List<int> conceptIds, {required bool accept}) _send;

  (int, int)? _userKey;
  List<KindSuggestion> _pending = const [];

  /// Answered here: a response from before the answer must not bring them back.
  final Set<int> _answered = {};
  int _refreshes = 0;
  bool _disposed = false;

  List<KindSuggestion> get pending => _pending;

  void _onAuthChanged() {
    final userKey = _auth.userDataKey;
    if (userKey == _userKey) return;
    _userKey = userKey;
    _answered.clear();
    _setPending(const []);
    unawaited(refresh());
  }

  /// Asks the server again. On failure the suggestions there are stay.
  Future<void> refresh() async {
    final userKey = _userKey;
    if (userKey == null) return;
    final refresh = ++_refreshes;
    final List<KindSuggestion> found;
    try {
      found = await _fetch();
    } catch (e) {
      debugPrint('Could not load kind suggestions: $e');
      return;
    }
    // A later refresh or another account answers instead.
    if (_disposed || refresh != _refreshes || userKey != _userKey) return;
    _setPending([
      for (final suggestion in found)
        if (!_answered.contains(suggestion.conceptId)) suggestion,
    ]);
  }

  /// Answers the pending suggestions toward [suggestedKind], or of those only [conceptIds] (the
  /// cards the user was shown). Throws when the server did not get it; they then stay pending.
  Future<void> answer(CardKind suggestedKind, {required bool accept, List<int>? conceptIds}) async {
    final answered = [
      for (final suggestion in _pending)
        if (suggestion.suggestedKind == suggestedKind && (conceptIds?.contains(suggestion.conceptId) ?? true))
          suggestion,
    ];
    if (answered.isEmpty) return;
    final ids = [for (final suggestion in answered) suggestion.conceptId];
    final userKey = _userKey;
    _answered.addAll(ids);
    _setPending([
      for (final suggestion in _pending)
        if (!ids.contains(suggestion.conceptId)) suggestion,
    ]);
    try {
      await _send(ids, accept: accept);
    } catch (_) {
      if (!_disposed && userKey == _userKey) {
        _answered.removeAll(ids);
        _setPending([..._pending, ...answered]);
      }
      rethrow;
    }
  }

  void _setPending(List<KindSuggestion> pending) {
    if (_disposed || (_pending.isEmpty && pending.isEmpty)) return;
    _pending = List.unmodifiable(pending);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _auth.removeListener(_onAuthChanged);
    super.dispose();
  }
}
