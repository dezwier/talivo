// `file` is the file system flutter_cache_manager answers with, here in memory.
// ignore_for_file: depend_on_referenced_packages
import 'dart:typed_data';

import 'package:file/file.dart';
import 'package:file/memory.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// The image disk cache without its plugins: every image is [bytes].
class FakeImageDiskCache implements BaseCacheManager {
  FakeImageDiskCache({this.bytes = const [1, 2, 3]});

  final List<int> bytes;
  final _files = MemoryFileSystem();
  final _kept = <String, FileInfo>{};

  /// The URLs fetched, oldest first.
  final List<String> downloads = [];

  /// Nothing can be fetched.
  bool offline = false;

  /// What is kept is past its age, so it is fetched again before it is used.
  bool expired = false;

  @override
  Future<FileInfo?> getFileFromCache(String key, {bool ignoreMemCache = false}) async => _kept[key];

  @override
  Future<FileInfo> downloadFile(String url, {String? key, Map<String, String>? authHeaders, bool force = false}) async {
    if (offline) throw Exception('offline');
    downloads.add(url);
    final file = _files.file('/${_kept.length}')..writeAsBytesSync(Uint8List.fromList(bytes));
    return _kept[key ?? url] =
        FileInfo(file, FileSource.Online, DateTime.now().add(const Duration(days: 1)), url);
  }

  @override
  Future<File> getSingleFile(String url, {String? key, Map<String, String>? headers}) async {
    final kept = _kept[key ?? url];
    if (kept != null && !expired) return kept.file;
    return (await downloadFile(url, key: key, authHeaders: headers)).file;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
