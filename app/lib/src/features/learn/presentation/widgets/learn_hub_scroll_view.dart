import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The Learn hub's scroll view: its [child] is at least the screen tall, so the
/// hub's bins chart fills what the rest leaves and all of it shows in one view.
/// It scrolls only when the screen is too short, and always pulls to refresh.
class LearnHubScrollView extends StatelessWidget {
  const LearnHubScrollView({
    super.key,
    required this.controller,
    required this.child,
    this.scrollKey = 'learn-hub-list',
  });

  final ScrollController controller;
  final Widget child;

  /// The scroll view's key (each tab's own).
  final String scrollKey;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final insets = MediaQuery.paddingOf(context);
        return SingleChildScrollView(
          key: ValueKey<String>(scrollKey),
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(top: insets.top, bottom: insets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0.0, constraints.maxHeight - insets.vertical),
            ),
            child: child,
          ),
        );
      },
    );
  }
}
