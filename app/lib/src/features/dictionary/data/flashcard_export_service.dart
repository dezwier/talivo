import 'dart:io' show Directory, File;

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/network_utils.dart';
import 'package:archipelago/src/features/dictionary/domain/flashcard_export.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

// Conditional import for web
import 'package:archipelago/src/features/dictionary/data/web_export_stub.dart'
    if (dart.library.html) 'web_export_web.dart' as web_export;

/// A request the server refused or that did not reach it; [message] is for the user.
class FlashcardExportFailure implements Exception {
  const FlashcardExportFailure(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Flashcard exports on the server (`/flashcard-exports`): the server prints the PDF in the
/// background and sends a push when it is ready; the app lists, downloads and shares them.
class FlashcardExportService {
  FlashcardExportService._();

  static const _path = '/flashcard-exports';

  static Never _fail(Object e) {
    if (e is ApiException) {
      throw FlashcardExportFailure(e.message, statusCode: e.statusCode);
    }
    if (e is FlashcardExportFailure) throw e;
    throw FlashcardExportFailure(NetworkUtils.formatNetworkError(e));
  }

  /// Weekly export quota: exported_this_week, limit (null = unlimited), remaining_this_week,
  /// resets_at (ISO; null = unlimited).
  static Future<Map<String, dynamic>> getExportQuota() async {
    try {
      final data = await ApiClient().get('/flashcard-export/quota') as Map<String, dynamic>;
      final exportedThisWeek = data['exported_this_week'] as int? ?? 0;
      final limit = data['limit'] as int?;
      final remaining = data['remaining_this_week'] as int? ??
          (limit != null ? (limit - exportedThisWeek).clamp(0, 0x7FFFFFFF) : null);
      return {
        'success': true,
        'data': {
          'exported_this_week': exportedThisWeek,
          'limit': limit,
          'remaining_this_week': remaining,
          'resets_at': data['resets_at'] as String?,
        },
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': NetworkUtils.formatNetworkError(e)};
    }
  }

  /// Queue an export; it is printed on the server whether or not the app stays open.
  static Future<FlashcardExport> create({
    required List<int> conceptIds,
    required String languageFront,
    required String languageBack,
    bool arrangeForA4 = false,
    bool includeTitleCard = false,
    bool landscape = false,
    List<String>? learningScriptCodes,
    int? topicId,
  }) async {
    try {
      final data = await ApiClient().post(_path, body: {
        'concept_ids': conceptIds,
        'languages_front': [languageFront],
        'languages_back': [languageBack],
        'arrange_for_a4': arrangeForA4,
        'include_title_card': includeTitleCard,
        'landscape': landscape,
        if (learningScriptCodes != null && learningScriptCodes.isNotEmpty)
          'learning_script_codes': learningScriptCodes,
        if (topicId != null) 'topic_id': topicId,
      });
      return FlashcardExport.fromJson(data as Map<String, dynamic>);
    } catch (e) {
      _fail(e);
    }
  }

  static Future<FlashcardExportList> list() async {
    try {
      final data = await ApiClient().get(_path);
      return FlashcardExportList.fromJson(data as Map<String, dynamic>);
    } catch (e) {
      _fail(e);
    }
  }

  static Future<FlashcardExport> get(String id) async {
    try {
      final data = await ApiClient().get('$_path/$id');
      return FlashcardExport.fromJson(data as Map<String, dynamic>);
    } catch (e) {
      _fail(e);
    }
  }

  /// The same cards and options again, as a new export (counts as an export).
  static Future<FlashcardExport> again(String id) async {
    try {
      final data = await ApiClient().post('$_path/$id/again');
      return FlashcardExport.fromJson(data as Map<String, dynamic>);
    } catch (e) {
      _fail(e);
    }
  }

  static Future<void> delete(String id) async {
    try {
      await ApiClient().delete('$_path/$id');
    } catch (e) {
      _fail(e);
    }
    await _localFile(id).then((f) async {
      if (f != null && await f.exists()) await f.delete();
    }).catchError((_) {});
  }

  /// Delete downloaded PDFs on this device, except those of [keep] (exports still ready).
  /// With no [keep] (logout, another account), all of them.
  static Future<void> clearDownloads({Set<String> keep = const {}}) async {
    if (kIsWeb) return;
    try {
      final root = Directory('${(await getTemporaryDirectory()).path}/flashcard_exports');
      if (!await root.exists()) return;
      await for (final entry in root.list()) {
        final id = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (!keep.contains(id)) await entry.delete(recursive: true);
      }
    } catch (_) {
      // Best effort: the OS clears the temp folder too.
    }
  }

  static Future<File?> _localFile(String id) async {
    if (kIsWeb) return null;
    final dir = Directory('${(await getTemporaryDirectory()).path}/flashcard_exports/$id');
    if (!await dir.exists()) return null;
    final files = await dir.list().where((e) => e is File).cast<File>().toList();
    return files.isEmpty ? null : files.first;
  }

  /// Download the PDF (once; kept in the cache) and open the share sheet (print, save to
  /// Files, send). On the web, the browser downloads it.
  static Future<void> open(FlashcardExport export) async {
    try {
      if (kIsWeb) {
        await _openOnWeb(export);
        return;
      }
      final file = await _download(export);
      try {
        await Share.shareXFiles(
          [XFile(file.path, mimeType: 'application/pdf')],
          subject: export.filename,
          sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1),
        );
      } on MissingPluginException {
        throw const FlashcardExportFailure(
          'Share plugin not available. Please ensure the app is properly installed and try again.',
        );
      }
    } catch (e) {
      _fail(e);
    }
  }

  static Future<Map<String, dynamic>> _link(String id) async =>
      await ApiClient().get('$_path/$id/download') as Map<String, dynamic>;

  static Future<File> _download(FlashcardExport export) async {
    final cached = await _localFile(export.id);
    if (cached != null && (export.fileSize == null || await cached.length() == export.fileSize)) {
      return cached;
    }
    final dir = Directory('${(await getTemporaryDirectory()).path}/flashcard_exports/${export.id}');
    await dir.create(recursive: true);
    final file = File('${dir.path}/${export.filename}');
    final part = File('${file.path}.part');
    final link = await _link(export.id);
    final url = link['url'] as String?;
    if (url == null) {
      // A server without a media bucket (local runs) serves the bytes itself.
      await part.writeAsBytes(await ApiClient().getBytes('$_path/${export.id}/file'));
    } else {
      // A signed bucket link: no auth header. Streamed, so a large PDF never sits in memory.
      final client = http.Client();
      try {
        final response = await client.send(http.Request('GET', Uri.parse(url)));
        if (response.statusCode != 200) {
          throw FlashcardExportFailure('Download failed (${response.statusCode})',
              statusCode: response.statusCode);
        }
        final sink = part.openWrite();
        try {
          await response.stream.pipe(sink);
        } finally {
          await sink.close();
        }
      } finally {
        client.close();
      }
    }
    return part.rename(file.path);
  }

  static Future<void> _openOnWeb(FlashcardExport export) async {
    final link = await _link(export.id);
    final url = link['url'] as String?;
    if (url != null) {
      await launchUrl(Uri.parse(url), webOnlyWindowName: '_blank');
      return;
    }
    final bytes = await ApiClient().getBytes('$_path/${export.id}/file');
    final result = web_export.downloadFileOnWeb(bytes,
        filename: export.filename, contentType: 'application/pdf');
    if (result['success'] != true) {
      throw FlashcardExportFailure(result['message'] as String? ?? 'Download failed');
    }
  }
}
