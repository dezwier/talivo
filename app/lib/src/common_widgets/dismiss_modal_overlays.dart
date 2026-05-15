import 'package:flutter/material.dart';

bool _suppressModalDismissSideEffects = false;

/// When true, the next modal dismiss must not run filter-sheet apply/refresh
/// callbacks (used before starting a single-card lesson from nested drawers).
bool consumeSuppressModalDismissSideEffects() {
  final suppress = _suppressModalDismissSideEffects;
  _suppressModalDismissSideEffects = false;
  return suppress;
}

/// Closes modal routes (bottom sheets, dialogs) above the app shell so tab
/// content (e.g. an active lesson) is visible again.
void dismissModalOverlayRoutes(BuildContext context) {
  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  if (navigator == null) return;
  navigator.popUntil((route) => route.isFirst);
}

/// Like [dismissModalOverlayRoutes] but skips filter apply-on-dismiss so a
/// lesson started from a nested drawer is not cleared by [refresh].
void dismissModalOverlayRoutesForLessonStart(BuildContext context) {
  _suppressModalDismissSideEffects = true;
  dismissModalOverlayRoutes(context);
}
