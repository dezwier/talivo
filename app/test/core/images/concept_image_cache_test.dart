import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/core/images/concept_image_cache.dart';

void main() {
  setUp(ConceptImageCache.debugResetMemory);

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
}
