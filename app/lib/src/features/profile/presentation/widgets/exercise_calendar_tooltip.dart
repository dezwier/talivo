import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Gap between the tapped day and the tooltip.
const kExerciseCalendarTooltipVerticalOffset = 16.0;

/// Inset from the safe viewport edges.
const kExerciseCalendarTooltipMargin = 8.0;

/// Keeps the calendar day tooltip inside [viewport], flipping above/below
/// the tap as needed.
Offset exerciseCalendarTooltipPosition({
  required Size viewport,
  required Size childSize,
  required Offset target,
}) {
  return positionDependentBox(
    size: viewport,
    childSize: childSize,
    target: target,
    verticalOffset: kExerciseCalendarTooltipVerticalOffset,
    preferBelow: false,
    margin: kExerciseCalendarTooltipMargin,
  );
}

class ExerciseCalendarTooltipLayoutDelegate extends SingleChildLayoutDelegate {
  ExerciseCalendarTooltipLayoutDelegate({required this.target});

  final Offset target;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return constraints.loosen();
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    return exerciseCalendarTooltipPosition(
      viewport: size,
      childSize: childSize,
      target: target,
    );
  }

  @override
  bool shouldRelayout(covariant ExerciseCalendarTooltipLayoutDelegate old) {
    return target != old.target;
  }
}
