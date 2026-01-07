import 'dart:html' as html show AnchorElement, Blob, Url;

/// Web-specific implementation for downloading files
Map<String, dynamic> downloadFileOnWeb(List<int> bytes) {
  try {
    final blob = html.Blob([bytes], 'application/pdf');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', 'flashcards.pdf')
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

