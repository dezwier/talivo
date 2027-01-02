import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/data/clip_store.dart';

Uint8List _clip(int byte) => Uint8List.fromList([byte]);

String _name(int id) => ClipStore.nameOf('lemma', '$id');

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('clips');
    ClipStore.debugUseDirectory(root);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('a clip written is read back, and removed', () async {
    await ClipStore.write(_name(7), _clip(3));
    expect(await ClipStore.read(_name(7)), [3]);
    expect(await ClipStore.has(_name(7)), isTrue);
    expect(File('${root.path}/${_name(7)}.mp3').existsSync(), isTrue);

    await ClipStore.remove(_name(7));
    expect(await ClipStore.read(_name(7)), isNull);
    expect(await ClipStore.has(_name(7)), isFalse);
  });

  test('a clip to play is an .mp3 file, another one at every call, and no kept clip', () async {
    final first = await ClipStore.playable(_clip(1));
    final second = await ClipStore.playable(_clip(2));
    expect(first.path, endsWith('.mp3'));
    expect(second.path, isNot(first.path));
    expect(first.readAsBytesSync(), [1]);
    expect(second.readAsBytesSync(), [2]);

    // Four files in turn: the fifth call takes the first one's place.
    await ClipStore.playable(_clip(3));
    await ClipStore.playable(_clip(4));
    final fifth = await ClipStore.playable(_clip(5));
    expect(fifth.path, first.path);
    expect(first.readAsBytesSync(), [5]);

    // The next run finds no clip among them.
    ClipStore.debugUseDirectory(root);
    expect(await ClipStore.has('0'), isFalse);
    await ClipStore.write(_name(7), _clip(9));
    expect(await ClipStore.read(_name(7)), [9]);
  });

  test('one clip per name, read by the address it was fetched for', () async {
    await ClipStore.write(_name(7), _clip(1), url: '/assets/audio/7/a.mp3?v=1');
    expect(await ClipStore.read(_name(7), url: '/assets/audio/7/a.mp3?v=1'), [1]);
    expect(await ClipStore.read(_name(7), url: '/assets/audio/7/a.mp3?v=2'), isNull);

    await ClipStore.write(_name(7), _clip(2), url: '/assets/audio/7/b.mp3?v=1');
    expect(await ClipStore.read(_name(7), url: '/assets/audio/7/a.mp3?v=1'), isNull);
    expect(await ClipStore.read(_name(7), url: '/assets/audio/7/b.mp3?v=1'), [2]);
    expect(await ClipStore.read(_name(7)), [2]);
    expect(root.listSync().where((file) => file.path.endsWith('.mp3')), hasLength(1));

    await ClipStore.remove(_name(7));
    expect(root.listSync(), isEmpty);
  });

  test('a clip written is read back, and the 1,001st pushes the oldest out', () async {
    for (var id = 1; id <= 1001; id++) {
      await ClipStore.write(_name(id), _clip(id % 256));
    }
    expect(await ClipStore.read(_name(1)), isNull);
    expect(await ClipStore.read(_name(2)), isNotNull);
    expect(await ClipStore.read(_name(1001)), isNotNull);
    // Each clip with the address beside it.
    expect(root.listSync().where((file) => file.path.endsWith('.mp3')), hasLength(1000));
    expect(root.listSync().length, 2000);
  });

  test('the clips of an earlier run go out oldest first', () async {
    final now = DateTime.now();
    for (var id = 1; id <= 1000; id++) {
      // The higher the id, the longer ago it was written.
      File('${root.path}/${_name(id)}.mp3')
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(now.subtract(Duration(minutes: id)));
    }
    await ClipStore.write(_name(2000), _clip(2));
    expect(await ClipStore.read(_name(1000)), isNull);
    expect(await ClipStore.read(_name(1)), isNotNull);
    expect(await ClipStore.read(_name(2000)), [2]);
  });

  test('names are file-safe and the same in every run', () {
    expect(ClipStore.nameOf('symbol', 'ja|あ'), matches(RegExp(r'^symbol_[0-9a-f]{8}$')));
    expect(ClipStore.nameOf('symbol', 'ja|あ'), ClipStore.nameOf('symbol', 'ja|あ'));
    expect(ClipStore.nameOf('symbol', 'ja|あ'), isNot(ClipStore.nameOf('symbol', 'ja|い')));
    // FNV-1a of 'a', a published value: a file kept by an earlier run is found.
    expect(ClipStore.nameOf('lemma', 'a'), 'lemma_e40c292c');
  });
}
