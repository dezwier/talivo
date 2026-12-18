import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_first_page.dart';

Map<String, dynamic> _page(int total, List<int> ids) => {
      'total': total,
      'items': [for (final id in ids) {'concept_id': id}],
    };

void main() {
  test('a cached page with the same total and cards is kept', () {
    expect(firstPageDiffers(_page(100, [1, 2, 3]), _page(100, [1, 2, 3])), isFalse);
  });

  test('another total replaces it (279 cached, 100 now)', () {
    expect(firstPageDiffers(_page(279, [1, 2, 3]), _page(100, [1, 2, 3])), isTrue);
  });

  test('other or reordered cards replace it', () {
    expect(firstPageDiffers(_page(100, [1, 2, 3]), _page(100, [1, 2, 4])), isTrue);
    expect(firstPageDiffers(_page(100, [1, 2, 3]), _page(100, [2, 1, 3])), isTrue);
    expect(firstPageDiffers(_page(100, [1, 2]), _page(100, [1, 2, 3])), isTrue);
  });
}
