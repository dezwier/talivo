import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/data/lemma_clip_store.dart';

Uint8List _clip(int byte) => Uint8List.fromList([byte]);

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('lemma_clips');
    LemmaClipStore.debugUseDirectory(root);
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('a clip written is read back, and removed', () async {
    await LemmaClipStore.write(7, _clip(3));
    expect(await LemmaClipStore.read(7), [3]);
    expect(File('${root.path}/7.mp3').existsSync(), isTrue);

    await LemmaClipStore.remove(7);
    expect(await LemmaClipStore.read(7), isNull);
  });

  test('one clip per lemma, read by the address it was fetched for', () async {
    await LemmaClipStore.write(7, _clip(1), url: '/assets/audio/7/a.mp3?v=1');
    expect(await LemmaClipStore.read(7, url: '/assets/audio/7/a.mp3?v=1'), [1]);
    expect(await LemmaClipStore.read(7, url: '/assets/audio/7/a.mp3?v=2'), isNull);

    await LemmaClipStore.write(7, _clip(2), url: '/assets/audio/7/b.mp3?v=1');
    expect(await LemmaClipStore.read(7, url: '/assets/audio/7/a.mp3?v=1'), isNull);
    expect(await LemmaClipStore.read(7, url: '/assets/audio/7/b.mp3?v=1'), [2]);
    expect(await LemmaClipStore.read(7), [2]);
    expect(root.listSync().where((file) => file.path.endsWith('.mp3')), hasLength(1));

    await LemmaClipStore.remove(7);
    expect(root.listSync(), isEmpty);
  });

  test('a clip written is read back, and the 1,001st pushes the oldest out', () async {
    for (var id = 1; id <= 1001; id++) {
      await LemmaClipStore.write(id, _clip(id % 256));
    }
    expect(await LemmaClipStore.read(1), isNull);
    expect(await LemmaClipStore.read(2), isNotNull);
    expect(await LemmaClipStore.read(1001), isNotNull);
    // Each clip with the address beside it.
    expect(root.listSync().where((file) => file.path.endsWith('.mp3')), hasLength(1000));
    expect(root.listSync().length, 2000);
  });

  test('the clips of an earlier run go out oldest first', () async {
    final now = DateTime.now();
    for (var id = 1; id <= 1000; id++) {
      // The higher the id, the longer ago it was written.
      File('${root.path}/$id.mp3')
        ..writeAsBytesSync([1])
        ..setLastModifiedSync(now.subtract(Duration(minutes: id)));
    }
    await LemmaClipStore.write(2000, _clip(2));
    expect(await LemmaClipStore.read(1000), isNull);
    expect(await LemmaClipStore.read(1), isNotNull);
    expect(await LemmaClipStore.read(2000), [2]);
  });
}
