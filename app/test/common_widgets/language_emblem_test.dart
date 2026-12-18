import 'dart:io';
import 'dart:ui' show instantiateImageCodec;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/learning_language_popup.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

import '../support/pump_app.dart';

/// The ancient and fictional languages: no country, so an object instead of a flag.
const _emblems = ['ag', 'bh', 'la', 'wy', 'cu', 'oe', 'on', 'pi', 'sa', 'dt', 'ev', 'hv'];

/// Width, height and the alpha of the four corners of the PNG at [path].
Future<(int, int, List<int>)> _png(WidgetTester tester, String path) async {
  final bytes = File(path).readAsBytesSync();
  return (await tester.runAsync(() async {
    final codec = await instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final data = (await image.toByteData())!;
    final w = image.width, h = image.height;
    int alpha(int x, int y) => data.getUint8((y * w + x) * 4 + 3);
    return (w, h, [alpha(0, 0), alpha(w - 1, 0), alpha(0, h - 1), alpha(w - 1, h - 1)]);
  }))!;
}

void main() {
  test('the ancient and fictional languages have emblems, the living ones flags', () {
    for (final code in _emblems) {
      expect(isLanguageEmblem(code), isTrue, reason: code);
    }
    for (final code in ['it', 'el', 'he', 'zh', 'eo', 'ia']) {
      expect(isLanguageEmblem(code), isFalse, reason: code);
    }
  });

  testWidgets('every emblem is an object on a transparent ground, sharp enough for the picker',
      (tester) async {
    for (final code in _emblems.where((c) => c != 'ev')) {
      final (w, h, corners) = await _png(tester, 'assets/languages/$code.png');
      expect((w, h), (384, 255), reason: '$code: 3x the flags, the same shape');
      expect(corners, everyElement(0), reason: '$code: no flag rectangle behind it');
    }
  });

  testWidgets('an emblem is drawn whole, without a flag\'s frame; a flag keeps its frame',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      const Row(children: [
        LanguageFlagWidget(key: ValueKey('hv'), languageCode: 'hv', size: 40),
        LanguageFlagWidget(key: ValueKey('it'), languageCode: 'it', size: 40),
      ]),
    );

    ClipRRect? frame(String key) => tester
        .widgetList<ClipRRect>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(ClipRRect)))
        .firstOrNull;
    expect(frame('hv'), isNull);
    expect(frame('it'), isNotNull);
  });

  testWidgets('the picker shows an emblem whole, not cropped to the flag tile', (tester) async {
    await pumpLocalizedApp(
      tester,
      LearningLanguagePopup(
        animation: const AlwaysStoppedAnimation<double>(1),
        items: [
          Language(code: 'hv', name: 'High Valyrian', hasGender: false, hasMultipleArticles: false),
          Language(code: 'it', name: 'Italian', hasGender: true, hasMultipleArticles: false),
        ],
      ),
      size: const Size(402, 874),
    );
    await tester.pump();

    BoxFit fitOf(String code) => tester
        .widget<FittedBox>(find.descendant(
            of: find.byKey(ValueKey(LearningLanguagePopup.flagKey(code))), matching: find.byType(FittedBox)))
        .fit;
    expect(fitOf('hv'), BoxFit.contain);
    expect(fitOf('it'), BoxFit.cover);
  });
}
