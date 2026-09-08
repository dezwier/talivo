import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';

User _user(String lang) {
  return User(
    id: 1,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'en',
    langLearning: lang,
    createdAt: '2026-01-01T00:00:00Z',
  );
}

CefrProgress _progress(
  String languageCode, {
  int vocabularyLevel = 8,
  int xp = 0,
}) {
  return CefrProgress(
    languageCode: languageCode,
    vocabulary: CefrTrackProgress(
      kind: CefrTrackKind.vocabulary,
      xp: xp,
      level: vocabularyLevel,
      xpIntoLevel: 10,
      xpToNext: 90,
    ),
    theory: const CefrTrackProgress.empty(CefrTrackKind.theory),
    communication: const CefrTrackProgress.empty(CefrTrackKind.communication),
  );
}

void main() {
  test('switching learning language re-fetches XP tracks', () async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    auth.debugSetCurrentUserForTest(_user('lt'));
    final loads = <String>[];
    final provider = CefrProgressProvider(
      auth,
      loader: (code) async {
        loads.add(code);
        return _progress(code, vocabularyLevel: code == 'lt' ? 8 : 3);
      },
    );
    addTearDown(provider.dispose);

    await provider.load();
    expect(loads, ['lt']);
    expect(provider.progress?.vocabulary.level, 8);

    var notified = 0;
    provider.addListener(() => notified++);
    auth.debugSetCurrentUserForTest(_user('it'));
    expect(notified, greaterThan(0));
    await provider.refresh();
    expect(loads, ['lt', 'it']);
    expect(provider.progress?.languageCode, 'it');
    expect(provider.progress?.vocabulary.level, 3);
  });

  test('lesson completion re-fetches XP tracks', () async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    auth.debugSetCurrentUserForTest(_user('lt'));
    final lessons = LessonCompletionNotifier();
    addTearDown(lessons.dispose);
    var xp = 100;
    final provider = CefrProgressProvider(
      auth,
      lessonCompletionNotifier: lessons,
      loader: (code) async => _progress(code, xp: xp, vocabularyLevel: 2),
    );
    addTearDown(provider.dispose);

    await provider.load();
    expect(provider.progress?.vocabulary.xp, 100);

    xp = 200;
    lessons.notifyLessonCompleted();
    await provider.refresh();
    expect(provider.progress?.vocabulary.xp, 200);
  });

  test('card-set changes re-fetch XP tracks', () async {
    final auth = AuthProvider();
    addTearDown(auth.dispose);
    auth.debugSetCurrentUserForTest(_user('lt'));
    final cards = UserCardsDataRefreshNotifier();
    addTearDown(cards.dispose);
    var xp = 40;
    final provider = CefrProgressProvider(
      auth,
      userCardsDataRefreshNotifier: cards,
      loader: (code) async => _progress(code, xp: xp, vocabularyLevel: 1),
    );
    addTearDown(provider.dispose);

    await provider.load();
    expect(provider.progress?.vocabulary.xp, 40);

    xp = 80;
    cards.request();
    await provider.refresh();
    expect(provider.progress?.vocabulary.xp, 80);
  });
}
