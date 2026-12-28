import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/kind_move_result.dart';

/// Moves a deck or a card between Words and Phrases. A dry run only says what the move would
/// do. Errors are thrown.
class KindMoveService {
  const KindMoveService();

  Future<KindMoveResult> moveDeck(int topicId, CardKind kind, {required bool dryRun}) =>
      _move('/topics/$topicId/move-kind', kind, dryRun);

  Future<KindMoveResult> moveCard(int conceptId, CardKind kind, {required bool dryRun}) =>
      _move('/concepts/$conceptId/move-kind', kind, dryRun);

  Future<KindMoveResult> _move(String path, CardKind kind, bool dryRun) async {
    final data = await ApiClient().post(path, body: {'kind': kind.apiValue, 'dry_run': dryRun});
    return KindMoveResult.fromJson(data as Map<String, dynamic>);
  }
}
