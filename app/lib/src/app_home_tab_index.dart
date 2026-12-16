/// Bottom-nav tab indices for [TalivoAppHome]. Keep in one place so the tabs
/// stay consistent (Cards / Learn / Profile; the bar's fourth item is the
/// learning language, not a tab). The Course is Learn in Theory mode.
abstract final class AppHomeTabIndex {
  static const cards = 0;
  static const learn = 1;
  static const profile = 2;
  static const count = 3;

  /// Any out-of-range index lands on Cards instead of crashing the shell.
  static int clamp(int index) => index >= 0 && index < count ? index : cards;
}
