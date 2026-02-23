/// App version. Single source of truth: pubspec.yaml.
/// ./run passes it from pubspec automatically. For release builds pass
/// --dart-define=APP_VERSION=x.y.z (version part before + from pubspec).
const String appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);
