/// App version. Single source of truth: pubspec.yaml.
/// learnfromdata shared/release passes it from pubspec (`make phone`, `make ios`, ...).
const String appVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);
