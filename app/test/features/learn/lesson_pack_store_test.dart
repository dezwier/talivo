import 'package:archipelago/src/features/learn/data/lesson_pack_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lesson_pack_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the store keeps a pack per subject, mode and language pair', () async {
    await LessonPackStore.write(userId: 7, kind: CardKind.words, native: 'en', learning: 'FR', pack: packOf('new', lessons: 2));
    expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'new', native: 'en', learning: 'fr'), isNotNull);
    expect(await LessonPackStore.read(userId: 7, kind: CardKind.sentences, cardMode: 'new', native: 'en', learning: 'fr'), isNull);
    expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'new', native: 'en', learning: 'es'), isNull);
    expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'learned', native: 'en', learning: 'fr'), isNull);
    expect(await LessonPackStore.read(userId: 8, kind: CardKind.words, cardMode: 'new', native: 'en', learning: 'fr'), isNull);
  });

  test('holdBack marks the Review and New packs of Words and Phrases of that user and pair, not Practice', () async {
    final packs = [
      for (final kind in CardKind.values)
        for (final mode in ['learned', 'new', 'practice'])
          for (final (user, learning) in [(7, 'fr'), (7, 'es'), (8, 'fr')]) (kind, mode, user, learning),
    ];
    for (final (kind, mode, user, learning) in packs) {
      await LessonPackStore.write(userId: user, kind: kind, native: 'en', learning: learning, pack: packOf(mode));
    }
    await LessonPackStore.holdBack(7, 'en', 'fr');
    final held = [
      for (final (kind, mode, user, learning) in packs)
        if ((await LessonPackStore.read(userId: user, kind: kind, cardMode: mode, native: 'en', learning: learning))!
            .heldBack)
          (kind, mode, user, learning),
    ];
    expect(held, [
      for (final kind in [CardKind.words, CardKind.sentences])
        for (final mode in ['learned', 'new']) (kind, mode, 7, 'fr'),
    ]);
  });

  test('a pack that cannot be read is no pack', () async {
    for (final broken in ['{"cardMode":"ne', '{"cardMode":"new"}']) {
      await ApiResponseCache.instance.set('pack_words_new_en_fr', 7, broken);
      expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'new', native: 'en', learning: 'fr'), isNull);
    }
  });
}
