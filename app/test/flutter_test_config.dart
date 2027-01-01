import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/lesson_service.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';
import 'package:archipelago/src/features/shared/data/language_change_store.dart';

/// Every test gets its own empty API cache and clip store, and no one listening for sent lessons.
/// The device folder comes from a plugin, which does not answer in a test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  late Directory cacheRoot;
  setUp(() {
    LessonService.debugReset();
    LanguageChangeStore.sending = null;
    cacheRoot = Directory.systemTemp.createTempSync('api_cache');
    ApiResponseCache.debugUseDirectory(cacheRoot);
    ClipStore.debugUseDirectory(Directory('${cacheRoot.path}/clips'));
  });
  tearDown(() {
    ApiResponseCache.debugUseDirectory(null);
    ClipStore.debugUseDirectory(null);
    if (cacheRoot.existsSync()) cacheRoot.deleteSync(recursive: true);
  });
  await testMain();
}
