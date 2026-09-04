import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/chat/domain/chat_cefr.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';

void main() {
  test('uses communication track level for Talks difficulty', () {
    const progress = CefrProgress(
      languageCode: 'lt',
      vocabulary: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
      theory: CefrTrackProgress.empty(CefrTrackKind.theory),
      communication: CefrTrackProgress(
        kind: CefrTrackKind.communication,
        value: 2500,
        level: 'B1',
        nextLevel: 'B2',
        nextThreshold: 3000,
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
          vocabulary: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
          theory: CefrTrackProgress.empty(CefrTrackKind.theory),
          communication: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            value: 400,
            level: null,
            nextLevel: 'A1',
            nextThreshold: 1000,
          ),
        ),
      ),
      'A1',
    );
  });

  test('ignores unknown communication levels', () {
    expect(
      talksCefrFromCommunicationProgress(
        const CefrProgress(
          languageCode: 'lt',
          vocabulary: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
          theory: CefrTrackProgress.empty(CefrTrackKind.theory),
          communication: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            value: 1000,
            level: 'Z9',
            nextLevel: 'A1',
            nextThreshold: 2000,
          ),
        ),
      ),
      'A1',
    );
  });
}
