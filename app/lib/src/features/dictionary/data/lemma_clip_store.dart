import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Audio clips of lemmas kept on the device, so they play without a connection. Files
/// `<application support>/lemma_clips/<lemmaId>.mp3`; at most 1,000, the least recently written go
/// first.
///
/// Nothing here throws: without its folder there is no clip. The files are small, so they are read
/// and written synchronously: a write is never interleaved with another.
class LemmaClipStore {
  static const int _maxClips = 1000;
  static final RegExp _fileName = RegExp(r'(\d+)\.mp3$');

  static Directory? _debugRoot;
  static Future<({Directory directory, Set<int> ids})>? _opened;

  /// Tests keep the clips in [root]; null: back to the device folder.
  @visibleForTesting
  static void debugUseDirectory(Directory? root) {
    _debugRoot = root;
    _opened = null;
  }

  /// The folder and the ids in it, the least recently written first. The folder is scanned once:
  /// from then on [write] and [remove] keep the ids.
  static Future<({Directory directory, Set<int> ids})> _open() => _opened ??= () async {
        try {
          final directory =
              _debugRoot ?? Directory('${(await getApplicationSupportDirectory()).path}/lemma_clips');
          directory.createSync(recursive: true);
          final written = <int, DateTime>{};
          for (final file in directory.listSync().whereType<File>()) {
            final id = _fileName.firstMatch(file.path)?.group(1);
            if (id != null) written[int.parse(id)] = file.statSync().modified;
          }
          final ids = written.keys.toList()..sort((a, b) => written[a]!.compareTo(written[b]!));
          return (directory: directory, ids: ids.toSet()); // a set that keeps this order
        } catch (_) {
          _opened = null; // The next call tries again.
          rethrow;
        }
      }();

  static File _file(Directory directory, int lemmaId) => File('${directory.path}/$lemmaId.mp3');

  static Future<Uint8List?> read(int lemmaId) async {
    try {
      final file = _file((await _open()).directory, lemmaId);
      if (!file.existsSync()) return null;
      final bytes = file.readAsBytesSync();
      return bytes.isEmpty ? null : bytes;
    } catch (error) {
      debugPrint('LemmaClipStore.read failed for $lemmaId: $error');
      return null;
    }
  }

  static Future<void> write(int lemmaId, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    try {
      final (:directory, :ids) = await _open();
      final file = _file(directory, lemmaId);
      // Renamed into place: the clip is the old one or the new one, never half of it.
      File('${file.path}.tmp')
        ..writeAsBytesSync(bytes, flush: true)
        ..renameSync(file.path);
      ids
        ..remove(lemmaId)
        ..add(lemmaId);
      while (ids.length > _maxClips) {
        final oldest = ids.first;
        ids.remove(oldest);
        final old = _file(directory, oldest);
        if (old.existsSync()) old.deleteSync();
      }
    } catch (error) {
      debugPrint('LemmaClipStore.write failed for $lemmaId: $error');
    }
  }

  static Future<void> remove(int lemmaId) async {
    try {
      final (:directory, :ids) = await _open();
      ids.remove(lemmaId);
      final file = _file(directory, lemmaId);
      if (file.existsSync()) file.deleteSync();
    } catch (error) {
      debugPrint('LemmaClipStore.remove failed for $lemmaId: $error');
    }
  }
}
