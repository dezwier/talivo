import 'dart:async';

import 'package:archipelago/src/utils/latest_load_runner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a request while a load runs gets one more load, with the inputs then',
      () async {
    var filter = 'before';
    final seen = <String>[];
    final gates = <Completer<void>>[];
    final runner = LatestLoadRunner(() {
      seen.add(filter);
      final gate = Completer<void>();
      gates.add(gate);
      return gate.future;
    });

    final first = runner.request();
    // The filters change while the first load runs (as on a cold start).
    filter = 'after';
    var secondDone = false;
    final second = runner.request().then((_) => secondDone = true);
    unawaited(runner.request()); // a third: no extra load

    gates[0].complete();
    await pumpEventQueue();
    expect(seen, ['before', 'after'], reason: 'the later request is not dropped');
    expect(secondDone, isFalse, reason: 'it waits for the load that saw it');

    gates[1].complete();
    await Future.wait([first, second]);
    expect(seen, ['before', 'after']);
    expect(runner.isRunning, isFalse);

    // Idle again: a new request starts a load straight away.
    final third = runner.request();
    expect(seen, ['before', 'after', 'after']);
    gates[2].complete();
    await third;
  });
}
