
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/network_utils.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// Platform-specific imports with conditionals
import 'package:path_provider/path_provider.dart';
import 'dart:io' show File;
import 'package:share_plus/share_plus.dart';

// Conditional import for web
import 'package:archipelago/src/features/dictionary/data/web_export_stub.dart'
    if (dart.library.html) 'web_export_web.dart' as web_export;

/// Parse filename from Content-Disposition header (e.g. "attachment; filename=flashcards.html").
String _filenameFromDisposition(Map<String, String> headers) {
  final disposition = headers['content-disposition'];
  if (disposition == null) return 'flashcards.pdf';
  final match = RegExp(r'filename=(?:"([^"]+)"|([^\s;]+))').firstMatch(disposition);
  if (match != null) {
    final name = match.group(1) ?? match.group(2);
    if (name != null && name.isNotEmpty) return name;
  }
  return 'flashcards.pdf';
}

class FlashcardExportService {
  /// True while a flashcard PDF export request is in flight (survives drawer close).
  static final ValueNotifier<bool> exportInProgress = ValueNotifier(false);

  static void setExportInProgress(bool value) {
    if (exportInProgress.value != value) {
      exportInProgress.value = value;
    }
  }

  /// Get weekly flashcard export quota.
  /// Returns exported_this_week, limit (null = unlimited), remaining_this_week, resets_at (ISO string; null = unlimited).
  static Future<Map<String, dynamic>> getExportQuota() async {
    try {
      final data = await ApiClient().get('/flashcard-export/quota') as Map<String, dynamic>;
      final exportedThisWeek = data['exported_this_week'] as int? ?? data['exportedThisWeek'] as int? ?? 0;
      final limit = data['limit'] as int?;
      final remainingFromApi = data['remaining_this_week'] as int? ?? data['remainingThisWeek'] as int?;
      final remainingThisWeek = remainingFromApi ?? (limit != null ? (limit - exportedThisWeek).clamp(0, 0x7FFFFFFF) : null);
      final resetsAt = data['resets_at'] as String? ?? data['resetsAt'] as String?;
      return {
        'success': true,
        'data': {
          'exported_this_week': exportedThisWeek,
          'limit': limit,
          'remaining_this_week': remainingThisWeek,
          'resets_at': resetsAt,
        },
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': NetworkUtils.formatNetworkError(e)};
    }
  }

  /// Export flashcards. Returns PDF if server can generate it, otherwise HTML (same content).
  ///
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> exportFlashcardsPdf({
    required List<int> conceptIds,
    required List<String> languagesFront,
    required List<String> languagesBack,
    bool arrangeForA4 = false,
    bool includeTitleCard = false,
    List<String>? learningScriptCodes,
  }) async {
    try {
      final requestBody = <String, dynamic>{
        'concept_ids': conceptIds,
        'languages_front': languagesFront,
        'languages_back': languagesBack,
        'arrange_for_a4': arrangeForA4,
        'include_title_card': includeTitleCard,
      };
      if (learningScriptCodes != null && learningScriptCodes.isNotEmpty) {
        requestBody['learning_script_codes'] = learningScriptCodes;
      }

      final result = await ApiClient().postBytesWithHeaders(
        '/flashcard-export/pdf',
        body: requestBody,
        timeout: ApiClient.longTimeout,
      );
      final bytes = result.bytes;
      final filename = _filenameFromDisposition(result.headers);

      if (kIsWeb) {
        final contentType = result.headers['content-type'] ?? 'application/pdf';
        return web_export.downloadFileOnWeb(bytes, filename: filename, contentType: contentType);
      } else {
        try {
          final tempDir = await getTemporaryDirectory();
          final file = File('${tempDir.path}/$filename');
          await file.writeAsBytes(bytes);

          try {
            await Share.shareXFiles(
              [XFile(file.path)],
              subject: filename.endsWith('.html') ? 'Flashcards HTML' : 'Flashcards PDF',
              sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
            );
          } on MissingPluginException {
            return {
              'success': false,
              'message':
                  'Share plugin not available. Please ensure the app is properly installed and try again.',
            };
          } catch (e) {
            return {
              'success': false,
              'message': 'Error sharing file: ${e.toString()}',
            };
          }

          return {'success': true};
        } catch (e) {
          if (e is MissingPluginException) {
            return {
              'success': false,
              'message':
                  'File system plugin not available. Please ensure the app is properly installed and try again.',
            };
          }
          return {
            'success': false,
            'message': 'Error saving file: ${e.toString()}',
          };
        }
      }
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } on MissingPluginException {
      return {
        'success': false,
        'message':
            'Plugin not available. Please ensure the app is properly installed and try again.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error exporting flashcards: ${e.toString()}',
      };
    }
  }
}
