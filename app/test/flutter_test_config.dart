import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/data/lemma_clip_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// Every test gets its own empty API cache and clip store. The device folder comes from a plugin, which does
/// not answer in a test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  late Directory cacheRoot;
  setUp(() {
    cacheRoot = Directory.systemTemp.createTempSync('api_cache');
    ApiResponseCache.debugUseDirectory(cacheRoot);
    LemmaClipStore.debugUseDirectory(Directory('${cacheRoot.path}/lemma_clips'));
  });
  tearDown(() {
    ApiResponseCache.debugUseDirectory(null);
    LemmaClipStore.debugUseDirectory(null);
    if (cacheRoot.existsSync()) cacheRoot.deleteSync(recursive: true);
  });
  await testMain();
}
