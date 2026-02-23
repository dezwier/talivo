import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/api_config.dart';

/// Service for generating and retrieving lemma audio recordings.
class LemmaAudioService {
  /// MIME type for lemma audio (MP3). Pass to [UrlSource] so AVPlayer on Darwin
  /// can set the source correctly; otherwise playback may fail with "Unknown error".
  static const String lemmaAudioMimeType = 'audio/mpeg';

  static int? _currentPlayingLemmaId;
  static final Map<int, void Function()> _stopCallbacks = {};

  /// Register a callback to stop this lemma's playback (used when another lemma starts).
  static void registerStopCallback(int lemmaId, void Function() stop) {
    _stopCallbacks[lemmaId] = stop;
  }

  /// Unregister when widget is disposed.
  static void unregisterStopCallback(int lemmaId) {
    _stopCallbacks.remove(lemmaId);
  }

  /// Returns true if this lemma can start playing. Stops any other currently playing lemma.
  static bool tryAcquirePlay(int lemmaId) {
    if (_currentPlayingLemmaId == lemmaId) return false; // Already playing this lemma
    if (_currentPlayingLemmaId != null) {
      _stopCallbacks[_currentPlayingLemmaId]?.call();
      _currentPlayingLemmaId = null;
    }
    _currentPlayingLemmaId = lemmaId;
    return true;
  }

  /// Call when play completes or errors so the same lemma can be played again.
  static void releasePlay(int lemmaId) {
    if (_currentPlayingLemmaId == lemmaId) {
      _currentPlayingLemmaId = null;
    }
  }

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

  /// Get the audio URL for a lemma (for display/fallback).
  /// Returns the full URL if audio exists, null otherwise.
  static String? getAudioUrl(String? audioPath) {
    if (audioPath == null || audioPath.isEmpty) return null;
    if (audioPath.startsWith('http://') || audioPath.startsWith('https://')) {
      return audioPath;
    }
    return '${ApiConfig.baseUrl}$audioPath';
  }

  /// Get the playback URL for a lemma by ID.
  /// Use this for playing audio so the file is streamed via the API (works when
  /// static /assets is not reachable, e.g. worker vs web on Railway).
  /// Appends api_key query param when set, since AVPlayer (audioplayers on iOS/macOS)
  /// cannot send custom headers.
  static String getPlaybackUrl(int lemmaId) {
    final base = '${ApiConfig.apiBaseUrl}/lemma-audio/$lemmaId';
    final key = ApiConfig.apiClientKey;
    if (key.isEmpty) return base;
    final separator = base.contains('?') ? '&' : '?';
    return '$base${separator}api_key=${Uri.encodeComponent(key)}';
  }

  /// Generate audio for all lemmas of a concept (web process). Call after lemma
  /// jobs complete so audio is created during the create flow.
  static Future<Map<String, dynamic>> generateAudioForConcept(int conceptId) async {
    try {
      final data = await ApiClient().post(
        '/lemma-audio/generate-for-concept',
        body: {'concept_id': conceptId},
      ) as Map<String, dynamic>?;
      return {
        'success': true,
        'generated': data?['generated'] as int? ?? 0,
        'total': data?['total'] as int? ?? 0,
        'errors': data?['errors'] as List<dynamic>?,
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Error: ${e.toString()}'};
    }
  }
}

