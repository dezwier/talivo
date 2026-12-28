import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/kind_suggestion_sheet.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/kind_suggestion_provider.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';

/// Shows nothing itself: while it is mounted, asks about pending kind suggestions, one sheet
/// per suggested kind. A card is asked about once; an answer that did not get through, or a
/// sheet closed without one, comes back with the next new suggestion or app start.
class KindSuggestionListener extends StatefulWidget {
  const KindSuggestionListener({super.key});

  @override
  State<KindSuggestionListener> createState() => _KindSuggestionListenerState();
}

class _KindSuggestionListenerState extends State<KindSuggestionListener> {
  late final KindSuggestionProvider _suggestions;
  final Set<int> _asked = {};
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _suggestions = context.read<KindSuggestionProvider>()..addListener(_scheduleAsk);
    _scheduleAsk();
  }

  @override
  void dispose() {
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
      final accept = await showKindSuggestionSheet(context, shown);
      if (!mounted) break;
      if (accept != null) unawaited(_answer(next.suggestedKind, ids, accept: accept));
    }
    _asking = false;
  }

  Future<void> _answer(CardKind suggestedKind, List<int> ids, {required bool accept}) async {
    final bridge = context.read<PendingCardsRefreshBridge>();
    final userCards = context.read<UserCardsDataRefreshNotifier>();
    final userId = context.read<AuthProvider>().currentUser?.id;
    try {
      await _suggestions.answer(suggestedKind, accept: accept, conceptIds: ids);
    } catch (e) {
      // Still pending: asked again like a sheet closed without an answer.
      if (mounted) {
        AppSnackbar.showError(context, toFriendlyNetworkMessage(e, fallback: 'Could not move. Please try again.'));
      }
      return;
    }
    if (!accept) return;
    await bridge.notifyCardsMoved(ids); // the Cards lists of both subjects
    userCards.request(userId: userId); // the Learn screens and the deck counts
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
