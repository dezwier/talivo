import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_tooltip.dart';

void main() {
  const child = Size(160, 32);

  test('centers above the target when there is room', () {
    final offset = exerciseCalendarTooltipPosition(
      viewport: const Size(400, 800),
      childSize: child,
      target: const Offset(200, 400),
    );
    expect(offset.dx, closeTo(200 - child.width / 2, 0.1));
    expect(
      offset.dy,
      closeTo(
        400 - kExerciseCalendarTooltipVerticalOffset - child.height,
        0.1,
      ),
    );
  });

  test('clamps to the right edge instead of overflowing', () {
    final offset = exerciseCalendarTooltipPosition(
      viewport: const Size(300, 800),
      childSize: child,
      target: const Offset(290, 400),
    );
    expect(
      offset.dx,
      closeTo(
        300 - kExerciseCalendarTooltipMargin - child.width,
        0.1,
      ),
    );
    expect(offset.dx, greaterThanOrEqualTo(kExerciseCalendarTooltipMargin));
    expect(offset.dx + child.width, lessThanOrEqualTo(300));
  });

  test('clamps to the left edge instead of overflowing', () {
    final offset = exerciseCalendarTooltipPosition(
      viewport: const Size(300, 800),
      childSize: child,
      target: const Offset(8, 400),
    );
    expect(offset.dx, closeTo(kExerciseCalendarTooltipMargin, 0.1));
    expect(offset.dx, greaterThanOrEqualTo(0));
  });

  test('flips below the target when there is no room above', () {
    final offset = exerciseCalendarTooltipPosition(
      viewport: const Size(300, 800),
      childSize: child,
      target: const Offset(150, 20),
    );
    expect(offset.dy, greaterThanOrEqualTo(kExerciseCalendarTooltipMargin));
    expect(
      offset.dy,
      closeTo(20 + kExerciseCalendarTooltipVerticalOffset, 0.1),
    );
    expect(offset.dy + child.height, lessThanOrEqualTo(800));
  });
}
