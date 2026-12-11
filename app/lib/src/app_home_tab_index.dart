/// Bottom-nav indices for [TalivoAppHome]. Keep in one place so Profile
/// shifts stay consistent (Cards / Course / Profile).
abstract final class AppHomeTabIndex {
  static const cards = 0;
  static const guide = 1;
  static const profile = 2;
  static const count = 3;

  /// Any out-of-range index (e.g. the removed Talks tab, or an old 3 for
  /// Profile) lands on Cards instead of crashing the shell.
  static int clamp(int index) => index >= 0 && index < count ? index : cards;
}
