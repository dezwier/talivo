/// Bottom-nav indices for [TalivoAppHome]. Keep in one place so the tabs
/// stay consistent (Cards / Learn / Course / Profile).
abstract final class AppHomeTabIndex {
  static const cards = 0;
  static const learn = 1;
  static const course = 2;
  static const profile = 3;
  static const count = 4;

  /// Any out-of-range index lands on Cards instead of crashing the shell.
  static int clamp(int index) => index >= 0 && index < count ? index : cards;
}
