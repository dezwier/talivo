import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';

/// Pins recently created/edited cards to the top and injects pending chrome rows
/// of [kind] not yet present in [serverItems].
List<PairedDictionaryItem> buildDictionaryDisplayItems({
  required List<PairedDictionaryItem> serverItems,
  required CardProcessingStore processingStore,
  required CardKind kind,
}) {
  final serverById = {
    for (final item in serverItems) item.conceptId: item,
  };
  final merged = <PairedDictionaryItem>[];
  final includedIds = <int>{};

  for (final conceptId in processingStore.pendingConceptIdsOf(kind)) {
    merged.add(
      processingStore.pairedItemForDisplay(
        conceptId: conceptId,
        serverItem: serverById[conceptId],
      ),
    );
    includedIds.add(conceptId);
  }

  for (final conceptId in processingStore.recentlyTouchedConceptIdsNewestFirst) {
    if (includedIds.contains(conceptId)) continue;
    // Only pin rows the server already returned for the active filters.
    if (!serverById.containsKey(conceptId)) continue;
    merged.add(
      processingStore.pairedItemForDisplay(
        conceptId: conceptId,
        serverItem: serverById[conceptId],
      ),
    );
    includedIds.add(conceptId);
  }

  for (final item in serverItems) {
    // add() is false for ids already shown: pinned rows, and repeats across
    // pages (the random sort reshuffles each page).
    if (includedIds.add(item.conceptId)) {
      merged.add(item);
    }
  }

  return merged;
}
