import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';

void main() {
  test('parses XP tracks and overall CEFR', () {
    final progress = CefrProgress.fromJson({
      'language_code': 'lt',
      'cefr': {
        'level': 'A1',
        'next_level': 'A2',
        'milestones': [
          {
            'kind': 'cards',
            'current': 10,
            'target': 50,
            'complete': false,
          },
        ],
      },
      'vocabulary': {
        'kind': 'vocabulary',
        'xp': 700,
        'level': 8,
        'xp_into_level': 40,
        'xp_to_next': 200,
        'sources': [
          {'kind': 'learn_word_card', 'count': 10, 'xp': 200},
          {'kind': 'graduate_word', 'count': 5, 'xp': 150},
        ],
      },
      'theory': {
        'kind': 'theory',
        'xp': 0,
        'level': 1,
        'xp_into_level': 0,
        'xp_to_next': 83,
      },
      'communication': {
        'kind': 'communication',
        'xp': 13034431,
        'level': 99,
        'xp_into_level': 0,
        'xp_to_next': 0,
      },
    });

    expect(progress.languageCode, 'lt');
    expect(progress.cefr.level, 'A1');
    expect(progress.cefr.nextLevel, 'A2');
    expect(progress.cefr.milestones, hasLength(1));
    expect(progress.cefr.milestones.first.kind, 'cards');

    expect(progress.vocabulary.xp, 700);
    expect(progress.vocabulary.level, 8);
    expect(progress.vocabulary.progress, closeTo(40 / 240, 0.0001));
    expect(progress.vocabulary.sources, hasLength(2));
    expect(progress.vocabulary.sources.first.kind, 'learn_word_card');

    expect(progress.theory.level, 1);
    expect(progress.communication.level, 99);
    expect(progress.communication.progress, 1);
  });

  test('each track keeps its own kind when the payload omits it', () {
    final progress = CefrProgress.fromJson(const {
      'language_code': 'lt',
      'vocabulary': {'xp': 1},
      'theory': {'xp': 2},
      'communication': {'xp': 3},
    });

    expect(progress.vocabulary.kind, CefrTrackKind.vocabulary);
    expect(progress.theory.kind, CefrTrackKind.theory);
    expect(progress.communication.kind, CefrTrackKind.communication);
    expect(progress.track(CefrTrackKind.theory).xp, 2);
  });

  test('progress is the share of the current level, full at the cap', () {
    const partial = CefrTrackProgress(
      kind: CefrTrackKind.vocabulary,
      xp: 500,
      level: 5,
      xpIntoLevel: 20,
      xpToNext: 80,
    );
    expect(partial.progress, 0.2);

    const topLevel = CefrTrackProgress(
      kind: CefrTrackKind.vocabulary,
      xp: 13034431,
      level: 99,
    );
    expect(topLevel.progress, 1);

    expect(const CefrTrackProgress.empty(CefrTrackKind.theory).progress, 1);
  });
}
