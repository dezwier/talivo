import 'dart:math' as math;

import 'package:archipelago/src/common_widgets/turning_card_lift.dart';
import 'package:flutter/material.dart';

/// Swipe left/right to dismiss cards from the dictionary hub (fly-off + collapse).
/// Disabled for now — conflicts with [kDictionaryCardHorizontalFlipDragEnabled].
/// Set to `true` to restore swipe dismiss; set flip drag to `false` if both are on.
const bool kDictionaryCardSwipeDismissEnabled = false;

/// Drag horizontally to Y-flip card faces (tap-to-flip still works either way).
const bool kDictionaryCardHorizontalFlipDragEnabled = true;

/// Resting horizontal inset for dictionary flashcards in hub / list layouts.
const double kDictionaryCardHorizontalMargin = 16.0;

/// Transparent vertical space between hub cards (trailing gutter on each row so
/// flip/swipe overflow is not clipped by list-item bounds).
const EdgeInsets kDictionaryCardVerticalGutter =
    EdgeInsets.fromLTRB(0, 0, 0, 16);

/// Extra top inset on dictionary card lists (scroll view padding, not per-row).
const double kDictionaryFirstCardExtraTopSpacing = 22;

/// Scroll padding for hub / drawer card lists (keeps spacing stable when the top row is dismissed).
const EdgeInsets kDictionaryCardListTopPadding =
    EdgeInsets.only(top: kDictionaryFirstCardExtraTopSpacing);

/// My cards list: same inset as the card to the screen edge.
const EdgeInsets kDictionaryHubCardListTopPadding =
    EdgeInsets.only(top: kDictionaryCardHorizontalMargin);

/// Outer padding for a dictionary list row (bottom gutter only; top spacing is on the list).
EdgeInsets dictionaryCardRowPadding() => kDictionaryCardVerticalGutter;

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

/// Uniform card shadow; [flipAngleRadians] adds a touch of depth mid-flip.
List<BoxShadow> dictionaryCardBoxShadow({double flipAngleRadians = 0}) {
  final depth =
      0.20 + (0.05 * math.sin(flipAngleRadians.abs()).clamp(0.0, 1.0));
  return [
    BoxShadow(
      color: Colors.black.withValues(alpha: depth * 0.45),
      blurRadius: 34,
      spreadRadius: 2,
    ),
    BoxShadow(
      color: Colors.black.withValues(alpha: depth),
      blurRadius: 16,
      spreadRadius: 0,
    ),
  ];
}

/// The flip inset around [card], which is [dictionaryCardContentWidth] wide and
/// does its own turning (a `CardSlab`, whose transform ignores hit tests:
/// perspective `rotateY` makes Flutter miss the visual card. The back face's
/// `rotateY(π)` un-mirror must also set `transformHitTests: false`, or overlay
/// buttons (settings vs report) swap).
///
/// While [turning] (mid-turn), the card is drawn in front of everything around
/// it but floating buttons: the cards above and below it, the top bars and a
/// drawer's header ([TurningCardLift]).
Widget dictionaryCardInteractionShell({
  required double layoutWidth,
  required double horizontalInset,
  required Widget card,
  bool turning = false,
}) {
  return TurningCardLift(
    lifted: turning,
    child: SizedBox(
      width: layoutWidth,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalInset),
          child: card,
        ),
      ),
    ),
  );
}
