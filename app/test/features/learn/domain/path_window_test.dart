import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/domain/path_window.dart';

void main() {
  final path = List.generate(10, (i) => i);

  test('the stop here in the middle: two on each side', () {
    final w = pathWindowOf(path, here: 5);
    expect(w.items, [3, 4, 5, 6, 7]);
    expect((w.hereIndex, w.position, w.total), (2, 6, 10));
  });

  test('the first stop: the window shifts right', () {
    final w = pathWindowOf(path, here: 0);
    expect(w.items, [0, 1, 2, 3, 4]);
    expect(w.hereIndex, 0);
  });

  test('the last stop: the window shifts left', () {
    final w = pathWindowOf(path, here: 9);
    expect(w.items, [5, 6, 7, 8, 9]);
    expect((w.hereIndex, w.position), (4, 10));
  });

  test('a path shorter than the window shows all of it', () {
    final w = pathWindowOf(const [0, 1, 2], here: 1);
    expect(w.items, [0, 1, 2]);
    expect(w.hereIndex, 1);
  });

  test('no stop here (all done): the last stops, none highlighted, at the end', () {
    final w = pathWindowOf(path, here: null);
    expect(w.items, [5, 6, 7, 8, 9]);
    expect((w.hereIndex, w.position, w.total), (-1, 10, 10));
  });

  test('all done up to a stop before the end: the window ends on it, at its place', () {
    final w = pathWindowOf(List.generate(10, (i) => i), here: null, doneThrough: 6);
    expect(w.items, [2, 3, 4, 5, 6]);
    expect(w.hereIndex, -1);
    expect(w.position, 7);
    expect(w.total, 10);
  });

  test('a wider reach', () {
    expect(pathWindowOf(path, here: 5, reach: 3).items, [2, 3, 4, 5, 6, 7, 8]);
  });

  test('an empty path', () {
    final w = pathWindowOf(const <int>[], here: null);
    expect(w.items, isEmpty);
    expect((w.hereIndex, w.position, w.total), (-1, 0, 0));
  });
}
