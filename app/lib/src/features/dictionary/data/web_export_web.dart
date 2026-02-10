import 'dart:html' as html show AnchorElement, Blob, Url;

/// Web-specific implementation for downloading files (PDF or HTML).
Map<String, dynamic> downloadFileOnWeb(
  List<int> bytes, {
  String? filename,
  String? contentType,
}) {
  try {
    final name = filename ?? 'flashcards.pdf';
    final type = contentType ?? 'application/pdf';
    final blob = html.Blob([bytes], type);
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', name)
      ..click();
    html.Url.revokeObjectUrl(url);

    return {
      'success': true,
    };
  } catch (e) {
    return {
      'success': false,
      'message': 'Error downloading file on web: ${e.toString()}',
    };
  }
}

