/// Platform-agnostic selected image for the create flow.
/// Holds bytes + filename so it works on web (no dart:io File).
class SelectedImageData {
  final List<int> bytes;
  final String filename;

  const SelectedImageData({
    required this.bytes,
    required this.filename,
  });
}
