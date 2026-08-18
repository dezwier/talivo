import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item_asymmetric_aspect.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('old bh-minus-fh correction oscillates; inferred rest settles', () {
    const fh = 400.0;
    const hRest = 120.0;
    const restActual = 150.0;
    const innerW = 300.0;

    var oldAspect = innerW / (fh - hRest);
    var newAspect = nextAsymBackImageAspect(
      frontHeight: fh,
      backRestHeight: hRest,
      innerWidth: innerW,
    );

    var oldFlipped = false;
    for (var i = 0; i < 8; i++) {
      final oldBh = innerW / oldAspect + restActual;
      var avail = fh - hRest;
      if (oldBh > fh + 0.5) {
        avail = (avail - (oldBh - fh)).clamp(1.0, double.infinity);
      }
      final nextOld = (innerW / avail).clamp(0.2, 2.0);
      if ((nextOld - oldAspect).abs() > 0.015) {
        oldFlipped = true;
      }
      oldAspect = nextOld;

      final newBh = innerW / newAspect + restActual;
      final nextNew = nextAsymBackImageAspect(
        frontHeight: fh,
        backRestHeight: hRest,
        innerWidth: innerW,
        fullBackHeight: newBh,
        previousAspect: newAspect,
      );
      newAspect = nextNew;
    }

    expect(oldFlipped, isTrue);

    final settled = nextAsymBackImageAspect(
      frontHeight: fh,
      backRestHeight: hRest,
      innerWidth: innerW,
      fullBackHeight: innerW / newAspect + restActual,
      previousAspect: newAspect,
    );
    expect(settled, closeTo(newAspect, 0.0001));
  });

  test('expand strip uses rest and min image, not full back height', () {
    expect(
      shouldReserveAsymExpandStrip(
        targetFrontHeight: 400,
        backRestHeight: 80,
        innerWidth: 300,
        maxAspect: 2,
      ),
      isFalse,
    );
    expect(
      shouldReserveAsymExpandStrip(
        targetFrontHeight: 200,
        backRestHeight: 120,
        innerWidth: 300,
        maxAspect: 2,
      ),
      isTrue,
    );
  });

  test('sticky flags do not toggle at the threshold', () {
    expect(
      nextStickyOverflowFlag(latched: true, overflow: -4),
      isTrue,
    );
    expect(
      nextStickyOverflowFlag(latched: true, overflow: -9),
      isFalse,
    );
    expect(
      nextStickyBilingualInline(
        latched: true,
        fitsInline: true,
        fitsComfortably: false,
      ),
      isTrue,
    );
    expect(
      nextStickyBilingualInline(
        latched: false,
        fitsInline: true,
        fitsComfortably: false,
      ),
      isFalse,
    );
  });
}
