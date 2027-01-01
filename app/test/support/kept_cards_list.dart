import 'dart:io';

import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Makes the kept Cards list of user [userId] one that was fetched [age] ago.
void ageKeptCards(Duration age, {int userId = 7, CardKind kind = CardKind.words, String learning = 'fr'}) =>
    File('${ApiResponseCache.debugRoot!.path}/$userId/${CardsListStore.nameOf(kind, 'en', learning)}.json')
        .setLastModifiedSync(DateTime.now().subtract(age));

/// Waits for the next second of the clock: the time of a file may be whole seconds.
Future<void> nextSecond() =>
    Future<void>.delayed(Duration(milliseconds: 1002 - DateTime.now().millisecondsSinceEpoch % 1000));
