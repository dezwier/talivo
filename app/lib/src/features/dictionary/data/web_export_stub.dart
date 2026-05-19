/// Stub file for non-web platforms
/// This file is used when dart.library.html is not available
library;

Map<String, dynamic> downloadFileOnWeb(
  List<int> bytes, {
  String? filename,
  String? contentType,
}) {
  // This should never be called on non-web platforms
  return {
    'success': false,
    'message': 'Web export not available on this platform',
  };
}

