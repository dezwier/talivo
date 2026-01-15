import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/api_config.dart';

/// Service for generating and retrieving lemma audio recordings.
class LemmaAudioService {
  /// Generate audio for a lemma using TTS.
  /// 
  /// Returns a map with:
  /// - 'success': bool
  /// - 'audioUrl': String? (if successful) - the audio URL path
  /// - 'message': String (if error)
  static Future<Map<String, dynamic>> generateAudio({
    required int lemmaId,
    String? term,
    String? description,
    String? languageCode,
  }) async {
    try {
      final body = <String, dynamic>{
        'lemma_id': lemmaId,
      };
      if (term != null) {
        body['term'] = term;
      }
      if (description != null) {
        body['description'] = description;
      }
      if (languageCode != null) {
        body['language_code'] = languageCode;
      }

      // The endpoint returns a FileResponse (binary), not JSON
      // ApiClient now returns null for non-JSON responses, which is expected for binary files
      await ApiClient().post('/lemma-audio/generate', body: body);
      // Response will be null for binary FileResponse, which indicates success
      // The endpoint returns a FileResponse, but we need to extract the audio_url
      // from the lemma. We'll need to fetch the lemma again to get the updated audio_url
      // For now, we'll construct the expected URL based on the lemma_id
      final audioUrl = '/assets/audio/$lemmaId.mp3';
      return {
        'success': true,
        'audioUrl': audioUrl,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Error generating audio: ${e.toString()}',
      };
    }
  }

  /// Get the audio URL for a lemma.
  /// Returns the full URL if audio exists, null otherwise.
  static String? getAudioUrl(String? audioPath) {
    if (audioPath == null || audioPath.isEmpty) return null;
    if (audioPath.startsWith('http://') || audioPath.startsWith('https://')) {
      return audioPath;
    }
    return '${ApiConfig.baseUrl}$audioPath';
  }
}

