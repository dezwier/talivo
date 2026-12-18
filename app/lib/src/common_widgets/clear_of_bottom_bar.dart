import 'package:flutter/widgets.dart';

/// Keeps [child] clear of a bar that floats over the home's content (Apple's glass tab bar on
/// iOS 26): it ends where the bar starts, and its own SafeArea no longer counts the bar. For
/// views with buttons at the bottom (a lesson), which must not sit under the bar. A list scrolls
/// under the bar instead, adding `MediaQuery.paddingOf(context).bottom` to its end.
class ClearOfBottomBar extends StatelessWidget {
  const ClearOfBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bar = MediaQuery.paddingOf(context).bottom;
    // One shape whatever the padding: iOS takes it away while the keyboard is up, and a lesson
    // rebuilt then would lose its focus and close the keyboard it had just opened, again and
    // again (a cloze exercise asks for the keyboard as it starts).
    return Padding(
      padding: EdgeInsets.only(bottom: bar),
      child: MediaQuery.removePadding(
        context: context,
        removeBottom: true,
        child: child,
      ),
    );
  }
}
