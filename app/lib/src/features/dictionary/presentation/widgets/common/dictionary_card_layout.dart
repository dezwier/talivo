import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Resting horizontal inset for dictionary flashcards in hub / list layouts.
const double kDictionaryCardHorizontalMargin = 16.0;

/// Vertical space between hub cards (top inset lives on the card so flip/swipe is not clipped).
const EdgeInsets kDictionaryCardVerticalGutter =
    EdgeInsets.fromLTRB(0, 0, 0, 16);

/// Extra top inset on the first dictionary-hub card only (not topic drawer).
const double kDictionaryFirstCardExtraTopSpacing = 22;

/// Outer padding for a dictionary list card; first card adds [kDictionaryFirstCardExtraTopSpacing].
EdgeInsets dictionaryCardOuterPadding({required bool isFirstCard}) {
  return EdgeInsets.fromLTRB(
    0,
    kDictionaryCardVerticalGutter.top +
        (isFirstCard ? kDictionaryFirstCardExtraTopSpacing : 0),
    0,
    kDictionaryCardVerticalGutter.bottom,
  );
}

/// Hub list spacing: which cards get the first-card top inset (22) vs only gutter (16 below).
///
/// Cards call [paddingFor] so they rebuild when the visible top card changes (e.g. swipe dismiss).
class DictionaryHubCardSpacingScope extends InheritedWidget {
  const DictionaryHubCardSpacingScope({
    super.key,
    required this.topInsetConceptIds,
    required super.child,
  });

  final Set<int> topInsetConceptIds;

  EdgeInsets paddingFor(int conceptId) {
    return dictionaryCardOuterPadding(
      isFirstCard: topInsetConceptIds.contains(conceptId),
    );
  }

  static DictionaryHubCardSpacingScope? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<DictionaryHubCardSpacingScope>();
  }

  @override
  bool updateShouldNotify(DictionaryHubCardSpacingScope oldWidget) {
    return !setEquals(topInsetConceptIds, oldWidget.topInsetConceptIds);
  }
}

/// Horizontal drag progress (0 = at rest, 1 = past dismiss threshold).
class DictionaryCardInteractionScope extends InheritedWidget {
  const DictionaryCardInteractionScope({
    super.key,
    required this.horizontalDragExtent,
    required super.child,
  });

  final double horizontalDragExtent;

  static double horizontalDragExtentOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<DictionaryCardInteractionScope>();
    return scope?.horizontalDragExtent ?? 0;
  }

  @override
  bool updateShouldNotify(DictionaryCardInteractionScope oldWidget) {
    return oldWidget.horizontalDragExtent != horizontalDragExtent;
  }
}

/// Side inset while Y-flipping only (swipe uses translate; animating inset on drag
/// parallaxes against the shell and shows a second white card behind).
double dictionaryCardHorizontalInset({
  required double flipAngleRadians,
}) {
  // sin(|angle|): 0 at front (0) and back (π), 1 at 90°.
  final flipExtent = math.sin(flipAngleRadians.abs()).clamp(0.0, 1.0);
  return kDictionaryCardHorizontalMargin * (1 - flipExtent);
}

/// Fixed face width so lemmas/images do not reflow while the outer shell inset animates.
double dictionaryCardContentWidth(double layoutWidth) {
  return math.max(0.0, layoutWidth - 2 * kDictionaryCardHorizontalMargin);
}

/// Pins [child] to [dictionaryCardContentWidth] inside a full-width row.
Widget dictionaryCardFixedWidthContent({
  required double layoutWidth,
  required Widget child,
  Alignment alignment = Alignment.topCenter,
}) {
  return Align(
    alignment: alignment,
    child: SizedBox(
      width: dictionaryCardContentWidth(layoutWidth),
      child: child,
    ),
  );
}

/// Flip inset + Y rotation; [card] should already be [dictionaryCardContentWidth] wide.
Widget dictionaryCardInteractionShell({
  required double layoutWidth,
  required double horizontalInset,
  required Matrix4 transform,
  required Widget card,
}) {
  return SizedBox(
    width: layoutWidth,
    child: Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalInset),
        child: Transform(
          alignment: Alignment.center,
          transform: transform,
          child: card,
        ),
      ),
    ),
  );
}
