import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/learn/domain/exercise.dart';
import 'package:archipelago/src/features/learn/domain/exercise_type.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/cloze_fallback_turnable_exercise_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/match_exercise_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/exercises/scaffold_from_image_exercise_widget.dart';

import '../../core/images/fake_image_disk_cache.dart';
import '../../support/exercise_fixtures.dart';
import '../../support/pump_app.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

/// As the API sends them: one on the CDN, one on the API.
const _cdnImage = 'https://media.talivo.org/assets/1.webp?v=3';
const _apiImage = '/assets/2.webp?v=5';

/// Lesson images kept by a pack show without a connection. They are kept under the address the API
/// sends (as the pack prefetch does), and the exercises ask for it resolved.
void main() {
  late FakeImageDiskCache disk;

  final house = conceptFixture(id: 1, learningTerm: 'la casa', description: 'a house', imageUrl: _cdnImage);
  final car = conceptFixture(id: 2, learningTerm: 'el coche', description: 'a car', imageUrl: _apiImage);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ConceptImageCache.debugResetMemory();
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    disk = FakeImageDiskCache(bytes: _png);
    ConceptImageCache.debugUseDiskCache(disk);
  });
  tearDown(() => ConceptImageCache.debugUseDiskCache(null));

  /// Pumps [child] with [kept] on the device and nothing to be fetched.
  Future<void> pumpOffline(WidgetTester tester, Widget child, {List<String> kept = const [_cdnImage, _apiImage]}) async {
    await tester.runAsync(() async {
      for (final url in kept) {
        await ConceptImageCache.keep(url);
      }
    });
    disk.offline = true;
    await pumpLocalizedApp(tester, child, size: const Size(800, 1600), providers: conceptCardProviders());
    // Reading and decoding an image are not fake-clock work.
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
  }

  /// The kept images on screen (1×1; the cards also draw flags).
  Iterable<RawImage> shown(WidgetTester tester) =>
      tester.widgetList<RawImage>(find.byType(RawImage)).where((raw) => raw.image?.width == 1);

  void expectImages(WidgetTester tester, int count) {
    expect(find.byIcon(Icons.broken_image), findsNothing);
    expect(shown(tester), hasLength(count));
  }

  testWidgets('match: the images to choose from', (tester) async {
    await pumpOffline(
      tester,
      MatchInfoImageExerciseWidget(
        exercise: matchExerciseFixture(type: ExerciseType.matchInfoImage, target: house, options: [house, car]),
        onComplete: () {},
      ),
    );
    expectImages(tester, 2);
  });

  testWidgets('match: the image asked about', (tester) async {
    await pumpOffline(
      tester,
      MatchImageInfoExerciseWidget(
        exercise: matchExerciseFixture(type: ExerciseType.matchImageInfo, target: car, options: [house, car]),
        onComplete: () {},
      ),
    );
    expectImages(tester, 1);
  });

  testWidgets('scaffold from the image', (tester) async {
    await pumpOffline(
      tester,
      ScaffoldFromImageExerciseWidget(
        exercise: Exercise(id: 'scaffold', type: ExerciseType.scaffoldFromImage, concept: car),
        onComplete: () {},
      ),
    );
    expectImages(tester, 1);
  });

  testWidgets('cloze: an image that is not named after its concept', (tester) async {
    const url = 'https://media.talivo.org/assets/users/ann.webp';
    await pumpOffline(
      tester,
      const SizedBox(
        height: 600,
        child: ClozeFallbackTurnableExerciseCard(imageUrl: url, frontContent: Text('front'), backContent: Text('back')),
      ),
      kept: [url],
    );
    expectImages(tester, 1);
  });

  testWidgets('an image that is not on the device shows as broken', (tester) async {
    await pumpOffline(
      tester,
      ScaffoldFromImageExerciseWidget(
        exercise: Exercise(id: 'scaffold', type: ExerciseType.scaffoldFromImage, concept: car),
        onComplete: () {},
      ),
      kept: const [],
    );
    expect(find.byIcon(Icons.broken_image), findsOneWidget);
  });
}
