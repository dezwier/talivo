import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/course/data/course_service.dart';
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

  test('every pair has Words and Phrases, so the switch always shows', () async {
    final provider = await make(_Courses({}));
    expect(provider.has(StudyMode.phrases), isTrue);
    expect(provider.modes, [StudyMode.vocabulary, StudyMode.phrases]);
    expect(provider.hasChoice, isTrue);
  });

  test('Phrases is picked at once and remembered', () async {
    final courses = _Courses({});
    final first = await make(courses);
    await first.select(StudyMode.phrases);
    expect(first.mode, StudyMode.phrases);

    final again = await make(courses);
    expect(again.mode, StudyMode.phrases);
  });

  test('defaults to Vocabulary, with the switch when the pair has a course', () async {
    final provider = await make(_Courses({'en-it'}));
    expect(provider.mode, StudyMode.vocabulary);
    expect(provider.hasCourse, isTrue);
  });

  test('a pair with symbols opens on Symbols, the first of the switch, until another is picked', () async {
    final provider = StudyModeProvider(auth, hasCourse: _Courses({'en-it'}).call, hasSymbols: (_) async => true);
    addTearDown(provider.dispose);
    await provider.settled;
    expect(provider.modes, [StudyMode.symbols, StudyMode.vocabulary, StudyMode.phrases, StudyMode.theory]);
    expect(provider.mode, StudyMode.symbols);
    await provider.select(StudyMode.vocabulary);

    final again = StudyModeProvider(auth, hasCourse: _Courses({'en-it'}).call, hasSymbols: (_) async => true);
    addTearDown(again.dispose);
    await again.settled;
    expect(again.mode, StudyMode.vocabulary); // remembered for this user and pair
  });

  test('a pair without a course is Vocabulary and ignores Theory', () async {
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

  test('signed out: Vocabulary, no course', () async {
    final provider = await make(_Courses({'en-it'}));
    auth.debugSetCurrentUserForTest(null);
    await provider.settled;
    expect(provider.hasCourse, isFalse);
    expect(provider.mode, StudyMode.vocabulary);
  });

  test("not ready until the pair's remembered mode is read; then ready", () async {
    final provider = StudyModeProvider(auth, hasCourse: _Courses({'en-it'}).call);
    addTearDown(provider.dispose);
    expect(provider.ready, isFalse);
    await provider.settled;
    expect(provider.ready, isTrue);

    auth.debugSetCurrentUserForTest(_user(learning: 'lt'));
    expect(provider.ready, isFalse, reason: 'another pair: its own mode is read first');
    await provider.settled;
    expect(provider.ready, isTrue);
  });

  test('cold start: a cards-due tap (Vocabulary) before the saved Theory is read wins', () async {
    final courses = _Courses({'en-it'});
    final first = await make(courses);
    await first.select(StudyMode.theory);

    final cold = StudyModeProvider(auth, hasCourse: courses.call);
    addTearDown(cold.dispose);
    await cold.select(StudyMode.vocabulary); // the push handler, before anything was read
    await cold.settled;
    expect(cold.mode, StudyMode.vocabulary);

    // And it is what is remembered now.
    final later = await make(courses);
    expect(later.mode, StudyMode.vocabulary);
  });

  test('a request made before the user is known applies to their pair', () async {
    auth.debugSetCurrentUserForTest(null);
    final courses = _Courses({'en-it'});
    final provider = StudyModeProvider(auth, hasCourse: courses.call);
    addTearDown(provider.dispose);
    await provider.select(StudyMode.theory);
    auth.debugSetCurrentUserForTest(_user());
    await provider.settled;
    expect(provider.mode, StudyMode.theory);
  });

  test('Theory asked for an uncached pair applies once the server says it has a course', () async {
    final courses = _Courses({'en-it'});
    final provider = StudyModeProvider(auth, hasCourse: courses.call);
    addTearDown(provider.dispose);
    await provider.select(StudyMode.theory);
    await provider.settled;
    expect(provider.hasCourse, isTrue);
    expect(provider.mode, StudyMode.theory);
  });

  test('Theory asked for a pair without a course stays Vocabulary', () async {
    final provider = StudyModeProvider(auth, hasCourse: _Courses({}).call);
    addTearDown(provider.dispose);
    await provider.select(StudyMode.theory);
    await provider.settled;
    expect(provider.mode, StudyMode.vocabulary);
  });

  test("the app's course check reads GET /course/status, never GET /course (which pins)", () async {
    final transport = _RecordingTransport();
    final provider = StudyModeProvider(auth, hasCourse: courseAvailabilityCheck(CourseService(transport: transport)));
    addTearDown(provider.dispose);
    await provider.settled;
    expect(provider.hasCourse, isTrue);
    expect(transport.paths, ['/course/status']);
  });
}

class _RecordingTransport implements CourseTransport {
  final paths = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) async {
    paths.add(path);
    return {'has_course': true, 'steps': const []};
  }

  @override
  Future<dynamic> post(String path, {Object? body}) async => paths.add(path);

  @override
  Future<dynamic> delete(String path, {Map<String, String>? queryParameters}) async => paths.add(path);
}
