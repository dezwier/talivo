/// Back-image aspect (width ÷ height) so explanation text stays put.
///
/// The full back height includes the current image. Subtracting that total from
/// available image height feeds the image size back into itself and makes the
/// lemma block jump every frame.
double nextAsymBackImageAspect({
  required double frontHeight,
  required double backRestHeight,
  required double innerWidth,
  double? fullBackHeight,
  double? previousAspect,
  bool reserveExpandStrip = false,
  double expandStripHeight = 26.0,
  double minAspect = 0.2,
  double maxAspect = 2.0,
}) {
  var avail = frontHeight - backRestHeight;
  if (reserveExpandStrip) {
    avail -= expandStripHeight;
  }
  if (fullBackHeight != null && previousAspect != null && previousAspect > 0) {
    final currentImageH = innerWidth / previousAspect;
    final inferredRest = fullBackHeight - currentImageH;
    if (inferredRest > backRestHeight + 0.5) {
      avail = frontHeight - inferredRest;
      if (reserveExpandStrip) {
        avail -= expandStripHeight;
      }
    }
  }
  if (avail < 1) {
    avail = 1;
  }
  final rawAspect = innerWidth / avail;
  if (rawAspect < minAspect) return minAspect;
  if (rawAspect > maxAspect) return maxAspect;
  return rawAspect;
}

/// Whether to reserve the collapsed show-more strip, without reading the
/// image-inclusive back height (that value oscillates with the image).
bool shouldReserveAsymExpandStrip({
  required double targetFrontHeight,
  required double backRestHeight,
  required double innerWidth,
  required double maxAspect,
  double overflowThreshold = 0.5,
}) {
  if (innerWidth <= 0 || maxAspect <= 0) return false;
  final minImageH = innerWidth / maxAspect;
  return backRestHeight + minImageH > targetFrontHeight + overflowThreshold;
}

/// Sticky show-more chrome so sub-pixel overflow cannot toggle every frame.
bool nextStickyOverflowFlag({
  required bool latched,
  required double overflow,
  double showAt = 0.5,
  double hideSlack = 8.0,
}) {
  if (latched) return overflow >= -hideSlack;
  return overflow > showAt;
}

/// Sticky inline vs stacked bilingual titles around the wrap threshold.
bool nextStickyBilingualInline({
  required bool latched,
  required bool fitsInline,
  required bool fitsComfortably,
}) {
  if (latched) return fitsInline;
  return fitsComfortably;
}

