import 'dart:math';
import 'dart:typed_data';

import 'package:archipelago/src/features/symbols/domain/ink.dart';

/// A square grid of on/off cells: a glyph as it is shown, or the ink drawn over it.
class GlyphMask {
  GlyphMask(this.size, [Uint8List? cells]) : cells = cells ?? Uint8List(size * size);

  final int size;
  final Uint8List cells;

  bool at(int x, int y) => x >= 0 && y >= 0 && x < size && y < size && cells[y * size + x] != 0;

  void set(int x, int y) {
    if (x >= 0 && y >= 0 && x < size && y < size) cells[y * size + x] = 1;
  }

  int get count {
    var n = 0;
    for (final cell in cells) {
      if (cell != 0) n++;
    }
    return n;
  }

  /// Every cell within [radius] cells of an on cell.
  GlyphMask grown(int radius) {
    if (radius <= 0) return GlyphMask(size, Uint8List.fromList(cells));
    final out = GlyphMask(size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (cells[y * size + x] == 0) continue;
        for (var dy = -radius; dy <= radius; dy++) {
          for (var dx = -radius; dx <= radius; dx++) {
            if (dx * dx + dy * dy <= radius * radius) out.set(x + dx, y + dy);
          }
        }
      }
    }
    return out;
  }
}

/// The ink of [strokes], drawn on a pad [padSize] wide and high, as a mask of [size] cells a side.
GlyphMask inkMask(Iterable<InkStroke> strokes, {required double padSize, required int size}) {
  final mask = GlyphMask(size);
  if (padSize <= 0) return mask;
  final scale = size / padSize;
  for (final stroke in strokes) {
    InkPoint? last;
    for (final p in stroke.points) {
      final from = last ?? p;
      final steps = max(1, (max((p.x - from.x).abs(), (p.y - from.y).abs()) * scale).ceil());
      for (var i = 0; i <= steps; i++) {
        final t = i / steps;
        mask.set(((from.x + (p.x - from.x) * t) * scale).floor(), ((from.y + (p.y - from.y) * t) * scale).floor());
      }
      last = p;
    }
  }
  return mask;
}

/// How well the ink follows a glyph.
class TraceResult {
  const TraceResult({required this.coverage, required this.stray, required this.missed});

  /// The share of the glyph the ink went over.
  final double coverage;

  /// The share of the ink that is away from the glyph.
  final double stray;

  /// The glyph's cells the ink did not reach: shown to the learner as what is missing.
  final GlyphMask missed;

  static const minCoverage = 0.72;
  static const maxStray = 0.35;

  bool get passed => coverage >= minCoverage && stray <= maxStray;
}

/// Compares [ink] with the [glyph] it was drawn over (masks of the same size). A cell counts as
/// reached within [reach] cells, so a line beside the glyph's stroke still follows it: by default
/// a twelfth of the mask, about a finger's wobble.
TraceResult checkTrace(GlyphMask glyph, GlyphMask ink, {int? reach}) {
  assert(glyph.size == ink.size);
  final size = glyph.size;
  final r = reach ?? max(1, size ~/ 12);
  final nearInk = ink.grown(r);
  final nearGlyph = glyph.grown(r);
  final missed = GlyphMask(size);
  var glyphCells = 0;
  var covered = 0;
  var inkCells = 0;
  var strayCells = 0;
  for (var i = 0; i < size * size; i++) {
    if (glyph.cells[i] != 0) {
      glyphCells++;
      if (nearInk.cells[i] != 0) {
        covered++;
      } else {
        missed.cells[i] = 1;
      }
    }
    if (ink.cells[i] != 0) {
      inkCells++;
      if (nearGlyph.cells[i] == 0) strayCells++;
    }
  }
  return TraceResult(
    coverage: glyphCells == 0 ? 0 : covered / glyphCells,
    stray: inkCells == 0 ? 0 : strayCells / inkCells,
    missed: missed,
  );
}
