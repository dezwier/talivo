import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/kind_suggestion_sheet.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/kind_suggestion_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shows nothing itself: while it is mounted, asks about pending kind suggestions, one sheet
/// per suggested kind. An open sheet closes when this unmounts or the account changes. A card is
/// asked about once; an answer that did not get through, or a sheet closed without one, comes back
/// with the next new suggestion or app start.
class KindSuggestionCoordinator extends StatefulWidget {
  const KindSuggestionCoordinator({super.key});

  @override
  State<KindSuggestionCoordinator> createState() => _KindSuggestionCoordinatorState();
}

class _KindSuggestionCoordinatorState extends State<KindSuggestionCoordinator> {
  late final KindSuggestionProvider _suggestions;
  late final AuthProvider _auth;
  final Set<int> _asked = {};
  bool _asking = false;

  /// The open sheet and the account it asks.
  Route<dynamic>? _sheet;
  (int, int)? _sheetUser;

  @override
  void initState() {
    super.initState();
    _suggestions = context.read<KindSuggestionProvider>()..addListener(_scheduleAsk);
    _auth = context.read<AuthProvider>()..addListener(_onAuthChanged);
    _scheduleAsk();
  }

  void _onAuthChanged() {
    if (_asking && _auth.userDataKey != _sheetUser) _closeSheet();
  }

  /// After the frame: the tree is locked while this unmounts, and a sheet just asked for has
  /// no route before it.
  void _closeSheet() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        final sheet = _sheet;
        _sheet = null;
        sheet?.navigator?.removeRoute(sheet);
      })
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _closeSheet();
    _suggestions.removeListener(_scheduleAsk);
    super.dispose();
  }

  /// After the frame: the provider may notify during a build.
  void _scheduleAsk() {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => unawaited(_ask()))
      ..ensureVisualUpdate();
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    while (mounted) {
      final next = _suggestions.pending.where((s) => !_asked.contains(s.conceptId)).firstOrNull;
      if (next == null) break;
      final shown = [
        for (final s in _suggestions.pending)
          if (s.suggestedKind == next.suggestedKind) s,
      ];
      final ids = [for (final s in shown) s.conceptId];
      _asked.addAll(ids);
      _sheetUser = _auth.userDataKey;
      final accept = await showKindSuggestionSheet(context, shown, onRoute: (route) => _sheet = route);
      _sheet = null;
      if (!mounted) break;
      if (accept != null) unawaited(_answer(next.suggestedKind, ids, accept: accept));
    }
    _asking = false;
  }

  Future<void> _answer(CardKind suggestedKind, List<int> ids, {required bool accept}) async {
    final bridge = context.read<PendingCardsRefreshBridge>();
    final userCards = context.read<UserCardsDataRefreshNotifier>();
    final userId = _auth.currentUser?.id;
    final failed = AppLocalizations.of(context)!.kindSuggestionAnswerFailed;
    try {
      await _suggestions.answer(suggestedKind, accept: accept, conceptIds: ids);
    } catch (_) {
      // Still pending: asked again like a sheet closed without an answer.
      if (mounted) AppSnackbar.showError(context, failed);
      return;
    }
    if (!accept) return;
    await bridge.notifyCardsMoved(ids); // the Cards lists of both subjects
    userCards.request(userId: userId); // the Learn screens and the deck counts
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
