import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Audio clips of lemmas kept on the device, so they play without a connection. One per lemma:
/// `<application support>/lemma_clips/<lemmaId>.mp3`, and beside it `<lemmaId>.url` with the
/// address it was fetched for (a lemma's text, and so its clip, can change). At most 1,000 clips,
/// the least recently written go first.
///
/// Nothing here throws: without its folder there is no clip. The files are small, so they are read
/// and written synchronously: a write is never interleaved with another.
class LemmaClipStore {
  static const int _maxClips = 1000;
  static final RegExp _fileName = RegExp(r'(\d+)\.mp3$');

  static Directory? _debugRoot;
  static Future<Directory>? _folder;
  static Future<Set<int>>? _index;

  /// Tests keep the clips in [root]; null: back to the device folder.
  @visibleForTesting
  static void debugUseDirectory(Directory? root) {
    _debugRoot = root;
    _folder = null;
    _index = null;
  }

  static Future<Directory> _directory() => _folder ??= () async {
        try {
          final directory =
              _debugRoot ?? Directory('${(await getApplicationSupportDirectory()).path}/lemma_clips');
          directory.createSync(recursive: true);
          return directory;
        } catch (_) {
          _folder = null; // The next call tries again.
          rethrow;
        }
      }();

  /// The ids of the clips, the least recently written first. The folder is scanned once: from then
  /// on [write] and [remove] keep the ids.
  static Future<Set<int>> _ids() => _index ??= () async {
        try {
          final written = <int, DateTime>{};
          for (final file in (await _directory()).listSync().whereType<File>()) {
            final id = _fileName.firstMatch(file.path)?.group(1);
            if (id != null) written[int.parse(id)] = file.statSync().modified;
          }
          final ids = written.keys.toList()..sort((a, b) => written[a]!.compareTo(written[b]!));
          return ids.toSet(); // a set that keeps this order
        } catch (_) {
          _index = null;
          rethrow;
        }
      }();

  static File _clip(Directory directory, int lemmaId) => File('${directory.path}/$lemmaId.mp3');

  static File _address(Directory directory, int lemmaId) => File('${directory.path}/$lemmaId.url');

  /// The clip of the lemma fetched for [url]; without a [url], whichever is kept.
  static Future<Uint8List?> read(int lemmaId, {String? url}) async {
    try {
      final directory = await _directory();
      if (url != null) {
        final address = _address(directory, lemmaId);
        if (!address.existsSync() || address.readAsStringSync() != url) return null;
      }
      final file = _clip(directory, lemmaId);
      if (!file.existsSync()) return null;
      final bytes = file.readAsBytesSync();
      return bytes.isEmpty ? null : bytes;
    } catch (error) {
      debugPrint('LemmaClipStore.read failed for $lemmaId: $error');
      return null;
    }
  }

  /// Keeps [bytes], fetched for [url] ('' when no address named it), in place of the lemma's clip.
  static Future<void> write(int lemmaId, Uint8List bytes, {String url = ''}) async {
    if (bytes.isEmpty) return;
    try {
      final directory = await _directory();
      final ids = await _ids();
      // Without an address while the clip is replaced: never another clip's.
      _delete(_address(directory, lemmaId));
      _put(_clip(directory, lemmaId), bytes);
      _put(_address(directory, lemmaId), utf8.encode(url));
      ids
        ..remove(lemmaId)
        ..add(lemmaId);
      while (ids.length > _maxClips) {
        final oldest = ids.first;
        ids.remove(oldest);
        _delete(_address(directory, oldest));
        _delete(_clip(directory, oldest));
      }
    } catch (error) {
      debugPrint('LemmaClipStore.write failed for $lemmaId: $error');
    }
  }

  static Future<void> remove(int lemmaId) async {
    try {
      final directory = await _directory();
      (await _ids()).remove(lemmaId);
      _delete(_address(directory, lemmaId));
      _delete(_clip(directory, lemmaId));
    } catch (error) {
      debugPrint('LemmaClipStore.remove failed for $lemmaId: $error');
    }
  }

  /// Renamed into place: the file is the old one or the new one, never half of it.
  static void _put(File file, List<int> bytes) => File('${file.path}.tmp')
    ..writeAsBytesSync(bytes)
    ..renameSync(file.path);

  static void _delete(File file) {
    if (file.existsSync()) file.deleteSync();
  }
}
