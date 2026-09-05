import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';

export 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart'
    show OverlayDismissSwipe, overlayDismissScope;

/// Locks the home drawer edge-swipe and enables thread dismiss while [enabled].
Widget talksThreadDismissScope({
  required bool enabled,
  required VoidCallback onDismiss,
  required Widget child,
}) {
  return overlayDismissScope(
    enabled: enabled,
    onDismiss: onDismiss,
    edgeKey: const ValueKey<String>('talks-thread-edge-back'),
    child: child,
  );
}

typedef TalksThreadDismissSwipe = OverlayDismissSwipe;
