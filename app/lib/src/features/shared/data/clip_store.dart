import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'package:archipelago/src/utils/stable_digest.dart';

/// Audio clips kept on the device, so they play without a connection. One per name ([nameOf]):
/// `<application support>/clips/<name>.mp3`, and beside it `<name>.url` with the link it was
/// fetched for (a lemma's text, and so its clip, can change). At most 1,000 clips, the least
/// recently written go first.
///
/// Nothing here throws but [playable]: without its folder there is no clip. The files are small, so
/// they are read and written synchronously: a write is never interleaved with another.
class ClipStore {
  static const int _maxClips = 1000;
  static const int _playableFiles = 4;
  static int _played = 0;
  static final RegExp _fileName = RegExp(r'([^/\\]+)\.mp3$');

  static Directory? _debugRoot;
  static Future<Directory>? _folder;
  static Future<Set<String>>? _index;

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
              _debugRoot ?? Directory('${(await getApplicationSupportDirectory()).path}/clips');
          directory.createSync(recursive: true);
          return directory;
        } catch (_) {
          _folder = null; // The next call tries again.
          rethrow;
        }
      }();

  /// What the clip of [id] among those of [kind] is kept under: safe as a file name.
  static String nameOf(String kind, String id) => '${kind}_${stableDigest(id)}';

  /// The names of the clips, the least recently written first. The folder is scanned once: from then
  /// on [write] and [remove] keep the names.
  static Future<Set<String>> _names() => _index ??= () async {
        try {
          final written = <String, DateTime>{};
          for (final file in (await _directory()).listSync().whereType<File>()) {
            final name = _fileName.firstMatch(file.path)?.group(1);
            if (name != null) written[name] = file.statSync().modified;
          }
          final names = written.keys.toList()..sort((a, b) => written[a]!.compareTo(written[b]!));
          return names.toSet(); // a set that keeps this order
        } catch (_) {
          _index = null;
          rethrow;
        }
      }();

  static File _clip(Directory directory, String name) => File('${directory.path}/$name.mp3');

  static File _address(Directory directory, String name) => File('${directory.path}/$name.url');

  /// The clip kept under [name] that was fetched for [url]; without a [url], whichever is kept.
  static Future<Uint8List?> read(String name, {String? url}) async {
    try {
      final directory = await _directory();
      if (url != null) {
        final address = _address(directory, name);
        if (!address.existsSync() || address.readAsStringSync() != url) return null;
      }
      final file = _clip(directory, name);
      if (!file.existsSync()) return null;
      final bytes = file.readAsBytesSync();
      return bytes.isEmpty ? null : bytes;
    } catch (error) {
      debugPrint('ClipStore.read failed for $name: $error');
      return null;
    }
  }

  /// Whether a clip is kept under [name], whatever link it was fetched for; it is not read.
  static Future<bool> has(String name) async {
    try {
      return (await _names()).contains(name);
    } catch (error) {
      debugPrint('ClipStore.has failed for $name: $error');
      return false;
    }
  }

  /// Keeps [bytes], fetched for [url] ('' when no link named it), in place of the clip [name].
  static Future<void> write(String name, Uint8List bytes, {String url = ''}) async {
    if (bytes.isEmpty) return;
    try {
      final directory = await _directory();
      final names = await _names();
      // Without an address while the clip is replaced: never another clip's.
      _delete(_address(directory, name));
      _put(_clip(directory, name), bytes);
      _put(_address(directory, name), utf8.encode(url));
      names
        ..remove(name)
        ..add(name);
      while (names.length > _maxClips) {
        final oldest = names.first;
        names.remove(oldest);
        _delete(_address(directory, oldest));
        _delete(_clip(directory, oldest));
      }
    } catch (error) {
      debugPrint('ClipStore.write failed for $name: $error');
    }
  }

  static Future<void> remove(String name) async {
    try {
      final directory = await _directory();
      (await _names()).remove(name);
      _delete(_address(directory, name));
      _delete(_clip(directory, name));
    } catch (error) {
      debugPrint('ClipStore.remove failed for $name: $error');
    }
  }

  /// [bytes] as an `.mp3` file for a player to open: `clips/playing/<0-3>.mp3`, the next one at
  /// every call, since a player does not load again the path it has loaded. Throws when the file
  /// cannot be written.
  static Future<File> playable(Uint8List bytes) async {
    final folder = Directory('${(await _directory()).path}/playing')..createSync(recursive: true);
    final file = File('${folder.path}/${_played++ % _playableFiles}.mp3');
    _put(file, bytes);
    return file;
  }

  /// Renamed into place: the file is the old one or the new one, never half of it.
  static void _put(File file, List<int> bytes) => File('${file.path}.tmp')
    ..writeAsBytesSync(bytes)
    ..renameSync(file.path);

  static void _delete(File file) {
    if (file.existsSync()) file.deleteSync();
  }
}
