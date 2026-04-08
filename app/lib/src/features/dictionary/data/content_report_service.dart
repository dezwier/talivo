import 'dart:typed_data';

import 'package:archipelago/src/core/api/api_client.dart';

/// API returns naive UTC ISO strings (same as notifications). Parse as UTC, then local for display.
DateTime _parseContentReportCreatedAt(String raw) {
  final s = raw.trim();
  final hasTz =
      s.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(s);
  final dt = hasTz ? DateTime.parse(s) : DateTime.parse('${s}Z');
  return dt.toLocal();
}

/// Latest report by the current user for a concept (from GET /content-reports/me).
class ContentReportMe {
  const ContentReportMe({
    required this.id,
    required this.status,
    required this.reportTargetType,
    this.reportedUserId,
    required this.reasonCode,
    this.reasonText,
    required this.createdAt,
    required this.hasScreenshot,
  });

  final int id;
  final String status;
  final String reportTargetType;
  final int? reportedUserId;
  final String reasonCode;
  final String? reasonText;
  /// Wall clock in the user's timezone (parsed from API UTC for display).
  final DateTime createdAt;
  final bool hasScreenshot;

  factory ContentReportMe.fromJson(Map<String, dynamic> json) {
    final idRaw = json['id'];
    final id = idRaw is int ? idRaw : (idRaw as num).toInt();
    return ContentReportMe(
      id: id,
      status: json['status'] as String,
      reportTargetType: (json['report_target_type'] as String?) ?? 'card',
      reportedUserId: (json['reported_user_id'] as num?)?.toInt(),
      reasonCode: json['reason_code'] as String,
      reasonText: json['reason_text'] as String?,
      createdAt: _parseContentReportCreatedAt(json['created_at'] as String),
      hasScreenshot: json['has_screenshot'] as bool,
    );
  }
}

/// Submit a user report for concept / lemma content (multipart API).
class ContentReportService {
  ContentReportService._();

  /// Latest report for [conceptId] by the signed-in user, or null if none.
  static Future<ContentReportMe?> fetchMe({
    int? conceptId,
    int? reportedUserId,
    String reportTargetType = 'card',
  }) async {
    final query = <String, String>{
      'report_target_type': reportTargetType,
    };
    if (conceptId != null) {
      query['concept_id'] = '$conceptId';
    }
    if (reportedUserId != null) {
      query['reported_user_id'] = '$reportedUserId';
    }
    final decoded = await ApiClient().get(
      '/content-reports/me',
      queryParameters: query,
    );
    if (decoded == null) {
      return null;
    }
    return ContentReportMe.fromJson(Map<String, dynamic>.from(decoded as Map));
  }

  /// Screenshot bytes for a report filed by the current user ([reportId] from [ContentReportMe.id]).
  static Future<Uint8List> fetchScreenshotBytes({required int reportId}) async {
    final bytes = await ApiClient().getBytes(
      '/content-reports/me/screenshot?report_id=$reportId',
    );
    return Uint8List.fromList(bytes);
  }

  static Future<void> submit({
    required int conceptId,
    String reportTargetType = 'card',
    int? reportedUserId,
    int? lemmaSourceId,
    int? lemmaTargetId,
    required String reasonCode,
    String? reasonText,
    List<int>? screenshotBytes,
    String? screenshotFilename,
  }) async {
    final fields = <String, String>{
      'reason_code': reasonCode,
      'report_target_type': reportTargetType,
    };
    if (conceptId > 0) {
      fields['concept_id'] = '$conceptId';
    }
    if (reportedUserId != null) {
      fields['reported_user_id'] = '$reportedUserId';
    }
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

  static Future<void> cancelMyReport({required int reportId}) async {
    await ApiClient().delete('/content-reports/me?report_id=$reportId');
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
