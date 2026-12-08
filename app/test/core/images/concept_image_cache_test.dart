import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/core/images/concept_card_image.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';

void main() {
  setUp(ConceptImageCache.debugResetMemory);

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
