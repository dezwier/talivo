import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';

User _user({int id = 7, String native = 'en', String learning = 'it'}) => User(
      id: id,
      username: 'tester',
      email: 'tester@example.com',
      langNative: native,
      langLearning: learning,
      createdAt: '2026-01-01T00:00:00Z',
    );

/// Answers whether a pair has a course from [courses] (`native-learning`), counting the checks.
class _Courses {
  _Courses(this.courses);

  final Set<String> courses;
  final checks = <String>[];
  Object? error;

  Future<bool> call(String native, String learning) async {
    checks.add('$native-$learning');
    if (error != null) throw error!;
    return courses.contains('$native-$learning');
  }
}

void main() {
  late AuthProvider auth;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    auth = AuthProvider()..debugSetCurrentUserForTest(_user());
  });
  tearDown(() => auth.dispose());

  Future<StudyModeProvider> make(_Courses courses) async {
    final provider = StudyModeProvider(auth, hasCourse: courses.call);
    addTearDown(provider.dispose);
    await provider.settled;
    return provider;
  }

  test('defaults to Vocabulary, with the switch when the pair has a course', () async {
    final provider = await make(_Courses({'en-it'}));
    expect(provider.mode, StudyMode.vocabulary);
    expect(provider.hasCourse, isTrue);
  });

  test('a pair without a course is Vocabulary, without the switch, and ignores Theory', () async {
    final provider = await make(_Courses({}));
    expect(provider.hasCourse, isFalse);
    await provider.select(StudyMode.theory);
    expect(provider.mode, StudyMode.vocabulary);
  });

  test('the mode is remembered on the device per user and pair', () async {
    final courses = _Courses({'en-it', 'en-lt'});
    final first = await make(courses);
    await first.select(StudyMode.theory);
    expect(first.mode, StudyMode.theory);

    // The same user and pair, another time: Theory again.
    final again = await make(courses);
    expect(again.mode, StudyMode.theory);

    // Another learning language: its own mode (Vocabulary by default).
    auth.debugSetCurrentUserForTest(_user(learning: 'lt'));
    await again.settled;
    expect(again.mode, StudyMode.vocabulary);
    expect(courses.checks, contains('en-lt'));

    // Back to Italian: Theory, as it was left.
    auth.debugSetCurrentUserForTest(_user(learning: 'it'));
    await again.settled;
    expect(again.mode, StudyMode.theory);

    // Another user on the same device: not theirs.
    auth.debugSetCurrentUserForTest(_user(id: 8));
    await again.settled;
    expect(again.mode, StudyMode.vocabulary);
  });

  test('a remembered Theory is forced to Vocabulary once the pair has no course', () async {
    final courses = _Courses({'en-it'});
    final first = await make(courses);
    await first.select(StudyMode.theory);

    courses.courses.clear();
    final later = await make(courses);
    expect(later.hasCourse, isFalse);
    expect(later.mode, StudyMode.vocabulary);
  });

  test('switching language re-evaluates the course', () async {
    final courses = _Courses({'en-it'});
    final provider = await make(courses);
    expect(provider.hasCourse, isTrue);

    auth.debugSetCurrentUserForTest(_user(learning: 'lt'));
    await provider.settled;
    expect(provider.hasCourse, isFalse);
    expect(courses.checks, ['en-it', 'en-lt']);
  });

  test('the course answer is cached per pair: known at once, then checked again', () async {
    final courses = _Courses({'en-it'});
    final first = await make(courses);
    await first.select(StudyMode.theory);

    // Offline next time: the cached answer keeps Theory and the switch.
    courses.error = Exception('offline');
    final offline = await make(courses);
    expect(offline.hasCourse, isTrue);
    expect(offline.mode, StudyMode.theory);
  });

  test('a slow answer for the previous pair does not land on the new one', () async {
    final slow = Completer<bool>();
    var calls = 0;
    final provider = StudyModeProvider(auth, hasCourse: (native, learning) {
      calls++;
      if (learning == 'it') return slow.future;
      return Future<bool>.value(false);
    });
    addTearDown(provider.dispose);
    await pumpEventQueue();
    expect(calls, 1); // Italian is being asked
    auth.debugSetCurrentUserForTest(_user(learning: 'lt'));
    await provider.settled;
    slow.complete(true);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 2);
    expect(provider.hasCourse, isFalse);
  });

  test('signed out: Vocabulary, no switch', () async {
    final provider = await make(_Courses({'en-it'}));
    auth.debugSetCurrentUserForTest(null);
    await provider.settled;
    expect(provider.hasCourse, isFalse);
    expect(provider.mode, StudyMode.vocabulary);
  });
}
