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

  test('a pack that cannot be read is no pack', () async {
    for (final broken in ['{"cardMode":"ne', '{"cardMode":"new"}']) {
      await ApiResponseCache.instance.set('pack_words_new_en_fr', 7, broken);
      expect(await LessonPackStore.read(userId: 7, kind: CardKind.words, cardMode: 'new', native: 'en', learning: 'fr'), isNull);
    }
  });
}
