/// 32-bit FNV-1a in hex. It names a file, so it is the same in every run, unlike
/// [Object.hashAll].
String stableDigest(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash.toRadixString(16).padLeft(8, '0');
}
