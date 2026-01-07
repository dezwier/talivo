import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../constants/api_config.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

// Platform-specific imports with conditionals
import 'package:path_provider/path_provider.dart';
import 'dart:io' show File;
import 'package:share_plus/share_plus.dart';

// Conditional import for web
import 'web_export_stub.dart'
    if (dart.library.html) 'web_export_web.dart' as web_export;

class FlashcardExportService {
  /// Export flashcards as PDF
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> exportFlashcardsPdf({
    required List<int> conceptIds,
    required List<String> languagesFront,
    required List<String> languagesBack,
    String layout = 'a6',
    bool fitToA4 = false,
    bool includeImageFront = true,
    bool includePhraseFront = true,
    bool includeIpaFront = true,
    bool includeDescriptionFront = true,
    bool includeImageBack = true,
    bool includePhraseBack = true,
    bool includeIpaBack = true,
    bool includeDescriptionBack = true,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.apiBaseUrl}/flashcard-export/pdf');
      
      final requestBody = {
        'concept_ids': conceptIds,
        'languages_front': languagesFront,
        'languages_back': languagesBack,
        'layout': layout,
        'fit_to_a4': fitToA4,
        'include_image_front': includeImageFront,
        'include_text_front': includePhraseFront, // Phrase is the term/title
        'include_ipa_front': includeIpaFront,
        'include_description_front': includeDescriptionFront,
        'include_image_back': includeImageBack,
        'include_text_back': includePhraseBack, // Phrase is the term/title
        'include_ipa_back': includeIpaBack,
        'include_description_back': includeDescriptionBack,
      };
      
      final headers = await ApiConfig.getAuthHeaders();
      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode(requestBody),
      );
      
      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;
        
        if (kIsWeb) {
          // Web platform: download file directly
          return web_export.downloadFileOnWeb(bytes);
        } else {
          // Mobile platforms: save to temp file and share
          try {
            final tempDir = await getTemporaryDirectory();
            final file = File('${tempDir.path}/flashcards.pdf');
            await file.writeAsBytes(bytes);
            
            // Share the file (don't await - let it open in background)
            // This allows the UI to stop loading immediately
            try {
              await Share.shareXFiles(
                [XFile(file.path)],
                subject: 'Flashcards PDF',
              );
            } on MissingPluginException {
              // Handle missing plugin exception specifically
              return {
                'success': false,
                'message': 'Share plugin not available. Please ensure the app is properly installed and try again.',
              };
            } catch (e) {
              // Other share errors
              return {
                'success': false,
                'message': 'Error sharing file: ${e.toString()}',
              };
            }
            
            return {
              'success': true,
            };
          } catch (e) {
            // Handle file system errors
            if (e is MissingPluginException) {
              return {
                'success': false,
                'message': 'File system plugin not available. Please ensure the app is properly installed and try again.',
              };
            }
            return {
              'success': false,
              'message': 'Error saving file: ${e.toString()}',
            };
          }
        }
      } else {
        final errorBody = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'message': errorBody['detail'] as String? ?? 'Failed to export flashcards',
        };
      }
    } on MissingPluginException {
      return {
        'success': false,
        'message': 'Plugin not available. Please ensure the app is properly installed and try again.',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error exporting flashcards: ${e.toString()}',
      };
    }
  }
}
