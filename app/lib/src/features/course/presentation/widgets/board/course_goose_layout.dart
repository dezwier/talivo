import 'dart:math' as math;
import 'dart:ui';

import 'package:archipelago/src/features/course/domain/course_cefr.dart';

/// Geometry and colours of the course's goose board: step sizes, the trail's
/// track, the CEFR tab gradients and the panorama behind the path.

const kCourseGooseStepSize = 66.0;
const kCourseGooseCurrentStepSize = 80.0;
const kCourseGooseBoardPad = kCourseGooseCurrentStepSize / 2 + 6;
const kCourseGooseMinStepSeparation = 124.0;
const kCourseGooseLabelBelow = 28.0;
const kCourseGooseBottomClearance = kCourseGooseLabelBelow + 8;
const kCourseGooseContinueTuck = 18.0;

/// Widest a square's title label gets; longer titles wrap to two lines.
const kCourseGooseLabelMaxWidth = 150.0;

const Color kCourseGooseDoneGreen = Color(0xFF6B8E5A);
const Color kCourseGooseDoneGreenSoft = Color(0xFF97B68A);
const Color kCourseGooseDoneGreenDeep = Color(0xFF4D7D50);
const Color kCourseGooseCurrentGold = Color.fromARGB(255, 223, 175, 17);
const Color kCourseGooseCurrentGoldDeep = Color(0xFFB8860B);
const Color kCourseGooseStarGold = Color(0xFFFFCA28);
const Color kCourseGoosePathGreen = Color(0xFF97B68A);
const Color kCourseGoosePathGrey = Color(0xFFB4B8B2);
const Color kCourseGooseDueOrange = Color(0xFFFFC75E);
const Color kCourseGooseDueOrangeDeep = Color(0xFFC77800);
const Color kCourseGooseBlueHighlight = Color(0xFFC5D4E8);
const Color kCourseGooseBlueSoft = Color(0xFF8AADC4);
const Color kCourseGooseBlueDeep = Color(0xFF3E5F7A);

const kCourseGooseGreenGradient = <Color>[
  Color(0xFFC5D9B8),
  kCourseGooseDoneGreenSoft,
  kCourseGooseDoneGreenDeep,
];

const kCourseGooseGoldGradient = <Color>[
  Color(0xFFF5D76E),
  kCourseGooseCurrentGold,
  kCourseGooseCurrentGoldDeep,
];

const kCourseGooseBlueGradient = <Color>[
  kCourseGooseBlueHighlight,
  kCourseGooseBlueSoft,
  kCourseGooseBlueDeep,
];

List<Color> courseCefrTabGradient(String cefr) {
  switch (courseNormalizeCefr(cefr)) {
    case 'B1':
    case 'B2':
      return kCourseGooseBlueGradient;
    case 'C1':
    case 'C2':
      return kCourseGooseGoldGradient;
    default:
      return kCourseGooseGreenGradient;
  }
}

Color courseCefrTabAccent(String cefr) => courseCefrTabGradient(cefr).last;

const kCoursePathBackground = 'assets/images/course_path_background.jpg';

/// Pixel size of [kCoursePathBackground]. Used so the panorama keeps its
/// aspect instead of stretching with the path card height.
const kCoursePathBackgroundPixelSize = Size(1536, 1024);

double coursePathBackgroundPanoramaHeight(double panelWidth) {
  final aspect = kCoursePathBackgroundPixelSize.width /
      kCoursePathBackgroundPixelSize.height;
  return panelWidth * kCourseCefrOrder.length / aspect;
}

int coursePathBackgroundPanelIndex(String? cefr) {
  final index = kCourseCefrOrder.indexOf(courseNormalizeCefr(cefr ?? ''));
  return index < 0 ? 0 : index;
}

/// Horizontal [Alignment.x] for the CEFR panel of the shared panorama.
/// A1 is -1 (left), C2 is 1 (right).
double coursePathBackgroundAlignX(String? cefr) {
  final last = kCourseCefrOrder.length - 1;
  if (last <= 0) return -1;
  return -1 + 2 * coursePathBackgroundPanelIndex(cefr) / last;
}

class CourseGooseTrack {
  const CourseGooseTrack({
    required this.size,
    required this.path,
    required this.steps,
    required this.center,
  });

  final Size size;
  final List<Offset> path;
  final List<Offset> steps;
  final Offset center;
}

void _appendSample(
  List<Offset> dense,
  List<double> cumulative,
  Offset point,
) {
  final prev = dense.last;
  dense.add(point);
  cumulative.add(cumulative.last + (point - prev).distance);
}

Offset _cubicPoint(Offset a, Offset c1, Offset c2, Offset b, double t) {
  final u = 1 - t;
  final uu = u * u;
  final tt = t * t;
  return Offset(
    uu * u * a.dx + 3 * uu * t * c1.dx + 3 * u * tt * c2.dx + tt * t * b.dx,
    uu * u * a.dy + 3 * uu * t * c1.dy + 3 * u * tt * c2.dy + tt * t * b.dy,
  );
}

/// One C per hop: leave the node downward through its center, bulge across,
/// and arrive at the next node from above through its center.
void _sampleCPath({
  required List<Offset> nodes,
  required double minX,
  required double maxX,
  required List<Offset> dense,
  required List<double> cumulative,
}) {
  dense.add(nodes.first);
  for (int i = 0; i < nodes.length - 1; i++) {
    final a = nodes[i];
    final b = nodes[i + 1];
    final drop = b.dy - a.dy;
    final vert = drop * 0.78;
    final cp1 = Offset(a.dx.clamp(minX, maxX), a.dy + vert);
    final cp2 = Offset(b.dx.clamp(minX, maxX), b.dy - vert);
    const samples = 36;
    for (int s = 1; s <= samples; s++) {
      _appendSample(
          dense, cumulative, _cubicPoint(a, cp1, cp2, b, s / samples));
    }
  }
}

/// Even CEFR tabs (A1, B1, C1) start on the left; odd tabs start on the right.
bool courseGooseStartsOnLeft(String? cefr) =>
    courseCefrOrderIndex(cefr ?? '').isEven;

/// One descending ribbon of C-curves. Steps alternate left/right on that path,
/// with a stable per-step x jitter so they don't sit on one vertical line.
CourseGooseTrack courseGooseTrack({
  required int count,
  required double width,
  int seed = 0,
  bool startOnLeft = true,
}) {
  if (count <= 0 || width <= 0) {
    return CourseGooseTrack(
      size: Size(width < 0 ? 0 : width, 0),
      path: const [],
      steps: const [],
      center: Offset.zero,
    );
  }

  const pad = kCourseGooseBoardPad;
  const spacing = kCourseGooseMinStepSeparation;
  const trackLeft = pad;
  final trackRight = math.max(trackLeft + spacing, width - pad);
  final cx = (trackLeft + trackRight) / 2;
  final half = math.max(1.0, (trackRight - trackLeft) / 2);
  final minAmp = half * 0.36;
  final maxAmp = half * 0.88;
  final drop = math.max(
    kCourseGooseStepSize + 28 + kCourseGooseLabelBelow,
    spacing * 0.82,
  );
  final height = math.max(0.0, (count - 1) * drop);
  final rng = math.Random(seed);

  final steps = [
    for (int i = 0; i < count; i++)
      Offset(
        cx +
            ((i.isEven == startOnLeft) ? -1.0 : 1.0) *
                (minAmp + rng.nextDouble() * (maxAmp - minAmp)),
        pad + height * i / math.max(1, count - 1),
      ),
  ];

  final dense = <Offset>[];
  final cumulative = <double>[0];
  _sampleCPath(
    nodes: steps,
    minX: 8,
    maxX: math.max(9, width - 8),
    dense: dense,
    cumulative: cumulative,
  );

  return CourseGooseTrack(
    size: Size(
      width,
      pad * 2 + height + kCourseGooseBottomClearance,
    ),
    path: dense,
    steps: steps,
    center: Offset(cx, pad + height / 2),
  );
}
