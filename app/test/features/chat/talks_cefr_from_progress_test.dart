import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/chat/domain/chat_cefr.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';

void main() {
  test('uses overall CEFR for Talks difficulty', () {
    const progress = CefrProgress(
      languageCode: 'lt',
      cefr: OverallCefrProgress(level: 'B1', nextLevel: 'B2'),
      vocabulary: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
      theory: CefrTrackProgress.empty(CefrTrackKind.theory),
      communication: CefrTrackProgress(
        kind: CefrTrackKind.communication,
        xp: 2500,
        level: 18,
      ),
    );
    expect(talksCefrFromCommunicationProgress(progress), 'B1');
  });

  test('Pre-A1 and missing progress fall back to A1', () {
    expect(talksCefrFromCommunicationProgress(null), 'A1');
    expect(
      talksCefrFromCommunicationProgress(const CefrProgress.empty('lt')),
      'A1',
    );
    expect(
      talksCefrFromCommunicationProgress(
        const CefrProgress(
          languageCode: 'lt',
          cefr: OverallCefrProgress.empty(),
          vocabulary: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
          theory: CefrTrackProgress.empty(CefrTrackKind.theory),
          communication: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            xp: 400,
            level: 5,
          ),
        ),
      ),
      'A1',
    );
  });

  test('ignores unknown overall CEFR values', () {
    expect(
      talksCefrFromCommunicationProgress(
        const CefrProgress(
          languageCode: 'lt',
          cefr: OverallCefrProgress(level: 'Z9', nextLevel: 'A1'),
          vocabulary: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
          theory: CefrTrackProgress.empty(CefrTrackKind.theory),
          communication: CefrTrackProgress.empty(CefrTrackKind.communication),
        ),
      ),
      'A1',
    );
  });
}
