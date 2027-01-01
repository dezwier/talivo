import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// Every test gets its own empty API cache. The device folder comes from a plugin, which does
/// not answer in a test.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  late Directory cacheRoot;
  setUp(() {
    cacheRoot = Directory.systemTemp.createTempSync('api_cache');
    ApiResponseCache.debugUseDirectory(cacheRoot);
  });
  tearDown(() {
    ApiResponseCache.debugUseDirectory(null);
    if (cacheRoot.existsSync()) cacheRoot.deleteSync(recursive: true);
  });
  await testMain();
}
