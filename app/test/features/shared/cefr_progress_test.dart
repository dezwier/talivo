import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';

void main() {
  test('parses the three tracks with their thresholds', () {
    final progress = CefrProgress.fromJson({
      'language_code': 'lt',
      'vocabulary': {
        'kind': 'vocabulary',
        'value': 700,
        'level': 'A1',
        'next_level': 'A2',
        'next_threshold': 1000,
        'thresholds': {'A1': 500, 'A2': 1000},
      },
      'theory': {
        'kind': 'theory',
        'value': 250,
        'level': null,
        'next_level': 'A1',
        'next_threshold': 1000,
        'thresholds': {'A1': 1000},
      },
      'communication': {
        'kind': 'communication',
        'value': 6000,
        'level': 'C2',
        'next_level': null,
        'next_threshold': null,
        'thresholds': {'C2': 6000},
      },
    });

    expect(progress.languageCode, 'lt');
    expect(progress.vocabulary.kind, CefrTrackKind.vocabulary);
    expect(progress.vocabulary.value, 700);
    expect(progress.vocabulary.level, 'A1');
    expect(progress.vocabulary.nextThreshold, 1000);
    expect(progress.vocabulary.thresholds['A2'], 1000);

    expect(progress.theory.kind, CefrTrackKind.theory);
    expect(progress.theory.level, isNull);

    expect(progress.communication.kind, CefrTrackKind.communication);
    expect(progress.communication.nextLevel, isNull);
  });

  test('each track keeps its own kind when the payload omits it', () {
    final progress = CefrProgress.fromJson(const {
      'language_code': 'lt',
      'vocabulary': {'value': 1},
      'theory': {'value': 2},
      'communication': {'value': 3},
    });

    expect(progress.vocabulary.kind, CefrTrackKind.vocabulary);
    expect(progress.theory.kind, CefrTrackKind.theory);
    expect(progress.communication.kind, CefrTrackKind.communication);
    expect(progress.track(CefrTrackKind.theory).value, 2);
  });

  test('progress is the share of the next threshold, capped at the top', () {
    const partial = CefrTrackProgress(
      kind: CefrTrackKind.vocabulary,
      value: 500,
      level: 'A1',
      nextLevel: 'A2',
      nextThreshold: 1000,
    );
    expect(partial.progress, 0.5);

    const topLevel = CefrTrackProgress(
      kind: CefrTrackKind.vocabulary,
      value: 20000,
      level: 'C2',
    );
    expect(topLevel.progress, 1);

    expect(const CefrTrackProgress.empty(CefrTrackKind.theory).progress, 1);
  });
}
