import 'package:archipelago/src/utils/prose_text_direction.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Arabic prose is laid out right to left', () {
    expect(
      proseTextDirection('هي اشترت رغيف عيش بلدي طازة من الفرن اللي جنبها.'),
      TextDirection.rtl,
    );
  });

  test('Latin and Cyrillic prose keep the surrounding direction', () {
    expect(proseTextDirection('She bought fresh bread.'), isNull);
    expect(
        proseTextDirection('Ол ескі автокөлігін сатып, жаңасын алды.'), isNull);
  });
}
