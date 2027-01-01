import 'dart:async';

import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/presentation/controllers/kept_board_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// A board is a word; what is kept and what the API answers are closures.
class _Boards extends KeptBoardController<String> {
  _Boards({required this.kept, required this.answer, required super.mayFetch});

  Future<String?> Function(int userId, String pair) kept;
  Future<String> Function(String pair) answer;
  final keptReads = <String>[];
  final fetches = <String>[];
  final changes = <(String?, bool)>[];

  /// What went to the device, and for whom.
  final written = <(int, String)>[];

  /// A lesson was written into the kept board since the answer was asked for.
  bool outdated = false;

  /// A board the subject cannot use; [shown] is what it holds of the one it can.
  String? broken;
  String? shown;
  int drops = 0;

  @override
  Future<String?> readKept(int userId, String native, String learning) {
    keptReads.add('$userId $native-$learning');
    return kept(userId, '$native-$learning');
  }

  @override
  Future<ApiAnswer<String>> fetch(String native, String learning) async {
    fetches.add('$userId $native-$learning');
    final value = await answer('$native-$learning');
    return (
      value: value,
      outdated: (int userId) => outdated,
      keep: (int userId) async => written.add((userId, value)),
    );
  }

  @override
  void boardChanged({required bool keepSelection}) {
    changes.add((board, keepSelection));
    shown = 'half';
    if (board == broken) throw StateError('no such board');
    shown = board;
  }

  @override
  void boardDropped() {
    drops++;
    shown = null;
  }
}

void main() {
  _Boards boards({String? kept, Future<String> Function()? fetch, Future<bool> Function(int userId)? mayFetch}) {
    final controller = _Boards(
      kept: (_, __) async => kept,
      answer: (_) => fetch?.call() ?? Future.value('new'),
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
    expect(c.board, isNull);
    expect(c.failed, isFalse);
    await pumpEventQueue();
    expect(c.board, 'old');
    expect(c.boardIsFresh, isFalse);
    gate.complete('new');
    await setting;
    expect(c.board, 'new');
    expect(c.boardIsFresh, isTrue);
    expect(c.changes, [('old', false), ('new', true)], reason: 'what was picked on the kept board stays');
  });

  test('updating: from the start of a load until what it ends on is told', () async {
    final told = <(String?, bool)>[];
    _Boards listen(_Boards c) => c..addListener(() => told.add((c.board, c.updating)));

    final online = listen(boards(kept: 'old'));
    await enFr(online);
    expect(told, [(null, false), ('old', true), ('new', false)]);

    for (final c in [
      boards(kept: 'old', fetch: () async => throw Exception('offline')),
      boards(kept: 'old', mayFetch: (_) async => false),
      boards(kept: 'old')..outdated = true,
    ]) {
      told.clear();
      await enFr(listen(c));
      expect(told, [(null, false), ('old', true), ('old', false)]);
    }
  });

  test('showKept, which drops the load that runs, ends the updating; so does another user', () async {
    final c = boards(kept: 'old', fetch: () => Completer<String>().future);
    unawaited(enFr(c));
    await pumpEventQueue();
    expect(c.updating, isTrue);
    await c.showKept();
    expect(c.updating, isFalse);
    unawaited(c.refresh());
    await pumpEventQueue();
    expect(c.updating, isTrue);
    c.forgetUnless(8);
    expect(c.updating, isFalse);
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

  test('nothing kept: the board is fetched though a lesson waits to be sent, shown and kept; then the gate is back',
      () async {
    final c = boards(mayFetch: (_) async => false);
    await enFr(c);
    expect(c.board, 'new');
    expect(c.boardIsFresh, isTrue);
    expect(c.failed, isFalse);
    expect(c.written, [(7, 'new')]);
    await c.refresh();
    expect(c.fetches, hasLength(1));
  });

  test('nothing kept and the request failed: it can be tried again, also while a lesson waits', () async {
    var online = false;
    final c = boards(mayFetch: (_) async => false, fetch: () async => online ? 'new' : throw Exception('offline'));
    await enFr(c);
    expect(c.board, isNull);
    expect(c.failed, isTrue);
    online = true;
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
    expect(none.updating, isFalse);
  });

  test('a slow answer for the previous pair never lands on the new one', () async {
    final french = Completer<String>();
    final italian = Completer<String>();
    final c = boards()..answer = (pair) => pair == 'en-fr' ? french.future : italian.future;
    final first = enFr(c);
    await pumpEventQueue();
    final second = c.setPair(userId: 7, nativeLanguage: 'en', learningLanguage: 'it');
    await pumpEventQueue();
    french.complete('French');
    await first;
    expect(c.board, isNull);
    expect(c.updating, isTrue);
    italian.complete('Italian');
    await second;
    expect(c.board, 'Italian');
    expect(c.written, [(7, 'Italian')]);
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
    c.answer = (_) => gate.future;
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
    expect(c.written, [(7, 'new')], reason: 'the late answer is not kept either');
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
    expect(c.updating, isTrue);
    gate.complete('new');
    await setting;
    expect(c.board, 'new');
  });

  test('showKept says whether it showed one', () async {
    final c = boards(kept: 'old');
    expect(await c.showKept(), isFalse, reason: 'no pair yet');
    await enFr(c);
    expect(await c.showKept(), isTrue);
    c.broken = 'cut off';
    c.kept = (_, __) async => 'cut off';
    expect(await c.showKept(), isFalse);
    c.kept = (_, __) async => null;
    expect(await c.showKept(), isFalse);
  });

  test('needsApi: once nothing is found on the device, until the API answers', () async {
    final looking = Completer<String?>();
    final asking = Completer<String>();
    final c = boards(fetch: () => asking.future)..kept = (_, __) => looking.future;
    final setting = enFr(c);
    expect(c.needsApi, isFalse, reason: 'the device was not looked at yet');
    looking.complete(null);
    await pumpEventQueue();
    expect(c.needsApi, isTrue);
    expect(c.failed, isFalse);
    asking.complete('new');
    await setting;
    expect(c.needsApi, isFalse);
    c.forgetUnless(8);
    expect(c.needsApi, isFalse, reason: 'another user, not looked at');

    final kept = boards(kept: 'old', fetch: () async => throw Exception('offline'));
    await enFr(kept);
    expect(kept.needsApi, isFalse);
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
    expect(c.written, isEmpty);
  });

  test('an answer from before a lesson another screen wrote down: the kept board shows, and stays', () async {
    final gate = Completer<String>();
    final c = boards(kept: 'old', fetch: () => gate.future);
    final setting = enFr(c);
    await pumpEventQueue();
    c
      ..kept = ((_, __) async => 'patched')
      ..outdated = true;
    gate.complete('from before the lesson');
    await setting;
    expect(c.board, 'patched');
    expect(c.boardIsFresh, isFalse);
    expect(c.written, isEmpty);
    expect(c.changes.map((change) => change.$1), isNot(contains('from before the lesson')));

    c.outdated = false;
    c.answer = (_) async => 'after the lesson';
    await c.refresh();
    expect(c.board, 'after the lesson');
    expect(c.boardIsFresh, isTrue);
    expect(c.written, [(7, 'after the lesson')]);
  });

  test('resume shows the kept board again, before the request answers', () async {
    final c = boards(kept: 'old');
    await enFr(c);
    final gate = Completer<String>();
    c
      ..kept = ((_, __) async => 'patched') // through another screen's controller
      ..answer = (_) => gate.future;
    final resuming = c.resume(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr');
    await pumpEventQueue();
    expect(c.board, 'patched');
    expect(c.boardIsFresh, isFalse);
    expect(c.changes.last, ('patched', true));
    gate.complete('newer');
    await resuming;
    expect(c.board, 'newer');
    expect(c.boardIsFresh, isTrue);
    expect(c.fetches, hasLength(2), reason: 'one request a load');
  });

  test('resume while a lesson waits to be sent ends on the kept board', () async {
    var may = true;
    final c = boards(kept: 'old', mayFetch: (_) async => may);
    await enFr(c);
    may = false;
    c.kept = (_, __) async => 'patched';
    await c.resume(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr');
    expect(c.board, 'patched');
    expect(c.boardIsFresh, isFalse);
    expect(c.fetches, hasLength(1));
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
    expect(c.written, isEmpty);
  });

  test('a kept board the subject cannot use counts as none: the load goes on, nothing of it stays', () async {
    final gate = Completer<String>();
    final c = boards(kept: 'broken', fetch: () => gate.future)..broken = 'broken';
    final setting = enFr(c);
    await pumpEventQueue();
    expect(c.board, isNull);
    expect(c.shown, isNull);
    expect(c.updating, isTrue);
    gate.complete('new');
    await setting;
    expect(c.board, 'new');
    expect(c.shown, 'new');

    await c.showKept();
    expect(c.board, 'new');
    expect(c.shown, 'new');
    expect(c.boardIsFresh, isTrue);
  });

  test('an answer the subject cannot use is a failed load, and is not kept', () async {
    final c = boards()..broken = 'new';
    await enFr(c);
    expect(c.board, isNull);
    expect(c.failed, isTrue);
    expect(c.written, isEmpty);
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

    c.answer = (pair) async => pair;
    await resume('fr');
    expect(c.board, 'en-fr');
    await resume('fr');
    expect(c.fetches, hasLength(3));
    await resume('it');
    expect(c.board, 'en-it');
    expect(c.learningLanguage, 'it');
  });
}
