import 'package:archipelago/src/core/api/api_client.dart';

/// Submit a user report for concept / lemma content (multipart API).
class ContentReportService {
  ContentReportService._();

  static Future<void> submit({
    required int conceptId,
    int? lemmaSourceId,
    int? lemmaTargetId,
    required String reasonCode,
    String? reasonText,
    List<int>? screenshotBytes,
    String? screenshotFilename,
  }) async {
    final fields = <String, String>{
      'concept_id': '$conceptId',
      'reason_code': reasonCode,
    };
    if (lemmaSourceId != null) {
      fields['lemma_source_id'] = '$lemmaSourceId';
    }
    if (lemmaTargetId != null) {
      fields['lemma_target_id'] = '$lemmaTargetId';
    }
    final trimmed = reasonText?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      fields['reason_text'] = trimmed;
    }

    Map<String, dynamic>? files;
    if (screenshotBytes != null &&
        screenshotBytes.isNotEmpty &&
        screenshotFilename != null &&
        screenshotFilename.isNotEmpty) {
      files = {
        'screenshot': (
          bytes: screenshotBytes,
          filename: screenshotFilename,
        ),
      };
    }

    await ApiClient().postMultipart(
      '/content-reports',
      fields: fields,
      files: files,
    );
  }
}

/// Values must match API [ALLOWED_REASON_CODES].
const List<String> kContentReportReasonCodes = [
  'spam',
  'harassment_or_abuse',
  'incorrect_or_misleading',
  'copyright_or_ip',
  'duplicate_or_low_quality',
  'other',
];
