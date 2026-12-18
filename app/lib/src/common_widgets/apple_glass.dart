import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/foundation.dart';

/// Whether Apple draws its own Liquid Glass controls here: on iPhone with iOS 26 or later. The
/// home's tab bar and the floating buttons over it use Apple's controls exactly then; elsewhere
/// the app draws its own.
abstract final class AppleGlass {
  static bool get isUsed =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.iOS &&
      (debugNativeGlass ?? PlatformVersion.shouldUseNativeGlass);

  /// Stands in for the iOS version in tests: whether Apple's glass is there.
  @visibleForTesting
  static bool? debugNativeGlass;
}
