import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/core/images/concept_card_image.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';

import 'fake_image_disk_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(ConceptImageCache.debugResetMemory);

  group('on the device', () {
    const url = 'https://media.talivo.org/assets/3.webp';
    late FakeImageDiskCache disk;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      disk = FakeImageDiskCache();
      ConceptImageCache.debugUseDiskCache(disk);
    });
    tearDown(() => ConceptImageCache.debugUseDiskCache(null));

    test('keep downloads an image once', () async {
      await ConceptImageCache.keep(url);
      await ConceptImageCache.keep(url);
      expect(disk.downloads, [url]);
      expect(ConceptImageCache.getMemoryImageBytes(url), isNull);
    });

    test('keep never throws', () async {
      disk.offline = true;
      await ConceptImageCache.keep(url);
      await ConceptImageCache.keep('');
      expect(disk.downloads, isEmpty);
    });

    test('a kept image past its age is shown when it cannot be fetched again', () async {
      await ConceptImageCache.keep(url);
      disk
        ..expired = true
        ..offline = true;
      expect(await ConceptImageCache.getImageBytes(url), [1, 2, 3]);
    });

    test('an image neither kept nor to be fetched is none', () async {
      disk.offline = true;
      expect(await ConceptImageCache.getImageBytes(url), isNull);
    });
  });

  test('concept ids come from WebP links and JPEG links from before', () {
    expect(conceptImagePath(7), '/assets/7.webp');
    expect(
        ConceptCardImage.conceptIdFromImageUrl(
            'https://media.talivo.org/assets/42.webp?v=3'),
        42);
    expect(ConceptCardImage.conceptIdFromImageUrl('/assets/42.jpg'), 42);
    expect(ConceptCardImage.conceptIdFromImageUrl('/assets/users/ann.webp'),
        isNull);
  });

  test('isPublicCdnUrl allows media.talivo.org and r2.dev', () {
    expect(
      ConceptImageCache.isPublicCdnUrl('https://media.talivo.org/assets/1.jpg'),
      isTrue,
    );
    expect(
      ConceptImageCache.isPublicCdnUrl('https://pub-abc.r2.dev/assets/1.jpg'),
      isTrue,
    );
    expect(
      ConceptImageCache.isPublicCdnUrl('https://api.talivo.org/assets/1.jpg'),
      isFalse,
    );
    expect(ConceptImageCache.isPublicCdnUrl('/assets/1.jpg'), isFalse);
  });

  test('memory maps evict oldest entries past the cap', () {
    final bytes = Uint8List.fromList([1, 2, 3]);
    for (var i = 1; i <= ConceptImageCache.maxMemoryEntries + 5; i++) {
      ConceptImageCache.warmLocalImageForConcept(i, bytes);
    }
    expect(
      ConceptImageCache.debugMemoryUrlCount,
      ConceptImageCache.maxMemoryEntries,
    );
    expect(ConceptImageCache.getMemoryImageBytesForConcept(1), isNull);
    expect(
      ConceptImageCache.getMemoryImageBytesForConcept(
        ConceptImageCache.maxMemoryEntries + 5,
      ),
      isNotNull,
    );
  });

  test('evictConcept removes previous CDN url from memory', () async {
    const cdnUrl = 'https://media.talivo.org/assets/42.jpg?v=10';
    final bytes = Uint8List.fromList([9, 8, 7]);
    ConceptImageCache.debugRememberBytes(cdnUrl, bytes);

    expect(ConceptImageCache.getMemoryImageBytes(cdnUrl), isNotNull);
    expect(ConceptImageCache.getMemoryImageBytesForConcept(42), isNotNull);

    await ConceptImageCache.evictConcept(42, previousUrl: cdnUrl);

    expect(ConceptImageCache.getMemoryImageBytesForConcept(42), isNull);
    expect(ConceptImageCache.debugMemoryUrlCount, 0);
  });
}
