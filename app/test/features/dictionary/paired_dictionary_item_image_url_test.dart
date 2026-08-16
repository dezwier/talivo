import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

void main() {
  PairedDictionaryItem item({String? imageUrl}) {
    return PairedDictionaryItem(
      conceptId: 1,
      imageUrl: imageUrl,
      imagePath1: imageUrl,
    );
  }

  test('preferIncomingImageUrl keeps current when incoming is empty', () {
    expect(
      PairedDictionaryItem.preferIncomingImageUrl(
        'https://media.talivo.org/assets/1.jpg?v=10',
        null,
      ),
      'https://media.talivo.org/assets/1.jpg?v=10',
    );
    expect(
      PairedDictionaryItem.preferIncomingImageUrl(
        'https://media.talivo.org/assets/1.jpg?v=10',
        '  ',
      ),
      'https://media.talivo.org/assets/1.jpg?v=10',
    );
  });

  test('lemma merge adopts a new cache-busted image url from the server', () {
    final local = item(imageUrl: 'https://media.talivo.org/assets/1.jpg?v=10');
    final server = item(imageUrl: 'https://media.talivo.org/assets/1.jpg?v=20');

    final merged = local.withLemmaPayloadFrom(server);

    expect(merged.imageUrl, 'https://media.talivo.org/assets/1.jpg?v=20');
    expect(merged.imagePath1, 'https://media.talivo.org/assets/1.jpg?v=20');
  });

  test('metadata merge adopts a new cache-busted image url', () {
    final local = item(imageUrl: 'https://media.talivo.org/assets/1.jpg?v=10');
    final incoming = item(imageUrl: 'https://media.talivo.org/assets/1.jpg?v=99');

    final merged = local.mergeConceptMetadataFrom(incoming);

    expect(merged.imageUrl, 'https://media.talivo.org/assets/1.jpg?v=99');
  });
}
