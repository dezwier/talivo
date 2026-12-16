import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/features/course/domain/course_cefr.dart';

/// The course path's backdrop: avatar-style shapes (the profile avatars' palettes and shapes) down
/// the whole length of a level's path, a palette and a seed per level so each level looks its own,
/// faint under a scrim. It scrolls with the path.
class CourseGoosePathBackground extends StatelessWidget {
  const CourseGoosePathBackground({
    super.key,
    this.cefr,
    this.opacity,
  });

  final String? cefr;

  /// How strong the art shows; by default [defaultOpacity].
  final double? opacity;

  /// (seed, palette) of a level's backdrop: the palettes follow the level tabs' colours, green for
  /// A, blue for B, gold for C, each level another. Unknown levels draw A1's.
  static (int, int) backdropFor(String? cefr) {
    final index = kCourseCefrOrder.indexOf(courseNormalizeCefr(cefr ?? ''));
    final level = index < 0 ? 0 : index;
    return (level, _levelPalettes[level % _levelPalettes.length]);
  }

  /// Fainter in light mode, where the grounds weigh more on the light surface; in dark mode a light
  /// ground (sand, ochre) shows fainter than a dark one, so no level turns grey.
  static double defaultOpacity(int palette, {required bool dark}) {
    if (!dark) return 0.26;
    final ground = kAvatarStylePalettes[palette % kAvatarStylePalettes.length].background;
    return 0.38 * math.min(1.0, 0.3 / ground.computeLuminance());
  }

  // Indexes into kAvatarStylePalettes: sage, forest, slate, navy, ochre, sand.
  static const _levelPalettes = [2, 7, 0, 4, 3, 6];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (seed, palette) = backdropFor(cefr);
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: Opacity(
              opacity: opacity ?? defaultOpacity(palette, dark: dark),
              child: AvatarStyleBackdrop(seed: seed, palette: palette),
            ),
          ),
          _CourseGoosePathScrim(dark: dark),
        ],
      ),
    );
  }
}

/// Light over the backdrop: a clear band behind the level tabs and a soft
/// fall-off at the edges. Dark mode lays a teal dusk over it.
class _CourseGoosePathScrim extends StatelessWidget {
  const _CourseGoosePathScrim({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (dark)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x8C0C1A1C),
                  Color(0x330F2420),
                  Color(0x99091412)
                ],
                stops: [0, 0.45, 1],
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.2),
              radius: 1.25,
              colors: [Color(0x00000000), Color(0x1F000000)],
              stops: [0.6, 1],
            ),
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            height: 96,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    surface.withValues(alpha: dark ? 0.55 : 0.6),
                    surface.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
