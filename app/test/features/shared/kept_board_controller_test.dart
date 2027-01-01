import 'dart:async';

import 'package:archipelago/src/features/shared/presentation/controllers/kept_board_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// A board is a word; what is kept and what the API answers are closures.
class _Boards extends KeptBoardController<String> {
  _Boards({required this.kept, required this.answer, required super.mayFetch});

  Future<String?> Function(int userId, String pair) kept;
  Future<String> Function(int? userId, String pair) answer;
  final keptReads = <String>[];
  final fetches = <String>[];
  final changes = <(String?, bool)>[];
  int drops = 0;

  @override
  Future<String?> readKept(int userId, String native, String learning) {
    keptReads.add('$userId $native-$learning');
    return kept(userId, '$native-$learning');
  }

  @override
  Future<String> fetch(int? userId, String native, String learning) {
    fetches.add('$userId $native-$learning');
    return answer(userId, '$native-$learning');
  }

  @override
  void boardChanged({required bool keepSelection}) => changes.add((board, keepSelection));

  @override
  void boardDropped() => drops++;
}

void main() {
  _Boards boards({String? kept, Future<String> Function()? fetch, Future<bool> Function(int userId)? mayFetch}) {
    final controller = _Boards(
      kept: (_, __) async => kept,
      answer: (_, __) => fetch?.call() ?? Future.value('new'),
      mayFetch: mayFetch ?? (_) async => true,
    );
    addTearDown(controller.dispose);
    return controller;
  }

  Future<void> enFr(_Boards c, {int? userId = 7}) =>
      c.setPair(userId: userId, nativeLanguage: 'en', learningLanguage: 'fr');

  test('the kept board shows before the request answers, then the answer replaces it', () async {
    final gate = Completer<String>();
    final c = boards(kept: 'old', fetch: () => gate.future);
    final setting = enFr(c);
    expect(c.loading, isTrue);
    await pumpEventQueue();
    expect(c.board, 'old');
    expect(c.loading, isFalse);
    expect(c.boardIsFresh, isFalse);
    gate.complete('new');
    await setting;
    expect(c.board, 'new');
    expect(c.boardIsFresh, isTrue);
    expect(c.changes, [('old', false), ('new', true)], reason: 'what was picked on the kept board stays');
  });

  test('the kept board shows while the lessons that wait are still being sent', () async {
    final sending = Completer<bool>();
    final c = boards(kept: 'old', mayFetch: (_) => sending.future);
    final setting = enFr(c);
    await pumpEventQueue();
    expect(c.board, 'old');
    expect(c.fetches, isEmpty);
    sending.complete(true);
    await setting;
    expect(c.board, 'new');
  });

  test('nothing is fetched while a lesson waits to be sent', () async {
    final c = boards(kept: 'old', mayFetch: (_) async => false);
    await enFr(c);
    expect(c.board, 'old');
    expect(c.fetches, isEmpty);
    expect(c.failed, isFalse);
    expect(c.boardIsFresh, isFalse);
  });

  test('nothing kept and nothing may be fetched: it has failed, and can be tried again', () async {
    var may = false;
    final c = boards(mayFetch: (_) async => may);
    await enFr(c);
    expect(c.board, isNull);
    expect(c.loading, isFalse);
    expect(c.failed, isTrue);
    may = true;
    await c.refresh();
    expect(c.board, 'new');
    expect(c.failed, isFalse);
  });

  test('a failed request keeps the kept board; with none kept it has failed', () async {
    final kept = boards(kept: 'old', fetch: () async => throw Exception('offline'));
    await enFr(kept);
    expect(kept.board, 'old');
    expect(kept.failed, isFalse);

    final none = boards(fetch: () async => throw Exception('offline'));
    await enFr(none);
    expect(none.board, isNull);
    expect(none.failed, isTrue);
    expect(none.loading, isFalse);
  });

  test('a slow answer for the previous pair never lands on the new one', () async {
    final french = Completer<String>();
    final italian = Completer<String>();
    final c = boards()..answer = (_, pair) => pair == 'en-fr' ? french.future : italian.future;
    final first = enFr(c);
    await pumpEventQueue();
    final second = c.setPair(userId: 7, nativeLanguage: 'en', learningLanguage: 'it');
    await pumpEventQueue();
    french.complete('French');
    await first;
    expect(c.board, isNull);
    expect(c.loading, isTrue);
    italian.complete('Italian');
    await second;
    expect(c.board, 'Italian');
  });

  test("a slow kept board of the previous user never shows, and nothing is fetched for them", () async {
    final slow = Completer<String?>();
    final c = boards()..kept = (userId, _) => userId == 7 ? slow.future : Future.value();
    final first = enFr(c);
    await enFr(c, userId: 8);
    slow.complete('of 7');
    await first;
    expect(c.board, 'new');
    expect(c.userId, 8);
    expect(c.fetches, ['8 en-fr']);
  });

  test('forgetUnless drops the board of a user who signed out; a load still running does not land', () async {
    final c = boards(kept: 'old');
    await enFr(c);
    c.forgetUnless(7);
    expect(c.board, 'new');

    final gate = Completer<String>();
    c.answer = (_, __) => gate.future;
    final refreshing = c.refresh();
    await pumpEventQueue();
    final drops = c.drops;
    c.forgetUnless(null);
    expect(c.board, isNull);
    expect(c.boardIsFresh, isFalse);
    expect(c.drops, drops + 1);
    gate.complete('late');
    await refreshing;
    expect(c.board, isNull);
  });

  test('showKept reads the file again and makes no request', () async {
    final c = boards(kept: 'old');
    await enFr(c);
    expect(c.boardIsFresh, isTrue);
    c.kept = (_, __) async => 'patched';
    await c.showKept();
    expect(c.board, 'patched');
    expect(c.boardIsFresh, isFalse);
    expect(c.fetches, hasLength(1));
    expect(c.changes.last, ('patched', true));
  });

  test('showKept with none kept leaves the board and the load that runs', () async {
    final gate = Completer<String>();
    final c = boards(fetch: () => gate.future);
    final setting = enFr(c);
    await pumpEventQueue();
    await c.showKept();
    expect(c.loading, isTrue);
    gate.complete('new');
    await setting;
    expect(c.board, 'new');
  });

  test('an answer asked for before showKept does not replace the board it showed', () async {
    final gate = Completer<String>();
    final c = boards(kept: 'old', fetch: () => gate.future);
    final setting = enFr(c);
    await pumpEventQueue();
    c.kept = (_, __) async => 'patched';
    await c.showKept();
    gate.complete('from before the lesson');
    await setting;
    expect(c.board, 'patched');
  });

  test('showKept of a user who signed out meanwhile shows nothing', () async {
    final c = boards(kept: 'old');
    await enFr(c);
    final showing = c.showKept();
    c.forgetUnless(null);
    await showing;
    expect(c.board, isNull);
  });

  test('an unreadable kept board counts as none', () async {
    final c = boards()..kept = (_, __) async => throw const FormatException('cut off');
    await enFr(c);
    expect(c.board, 'new');
    await c.showKept();
    expect(c.board, 'new');
  });

  test('no signed-in user: nothing is read from the device, the board is fetched', () async {
    final c = boards(kept: 'old', mayFetch: (_) async => false);
    await enFr(c, userId: null);
    await c.showKept();
    expect(c.keptReads, isEmpty);
    expect(c.fetches, ['null en-fr']);
    expect(c.board, 'new');
  });

  test('resume: the same pair loads again once shown or failed, another pair is set', () async {
    final gate = Completer<String>();
    final c = boards(fetch: () => gate.future);
    Future<void> resume(String learning) =>
        c.resume(userId: 7, nativeLanguage: ' EN', learningLanguage: learning);
    final first = enFr(c);
    await pumpEventQueue();
    await resume('fr');
    expect(c.fetches, hasLength(1), reason: 'its first load still runs');
    gate.completeError(Exception('offline'));
    await first;
    expect(c.failed, isTrue);

    c.answer = (_, pair) async => pair;
    await resume('fr');
    expect(c.board, 'en-fr');
    await resume('fr');
    expect(c.fetches, hasLength(3));
    await resume('it');
    expect(c.board, 'en-it');
    expect(c.learningLanguage, 'it');
  });
}
