import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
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

  /// True when this lemma is already the active playback (second tap should no-op).
  static bool isLemmaCurrentlyPlaying(int lemmaId) =>
      _currentPlayingLemmaId == lemmaId;

  /// Canonical client-side path after audio exists on the server (matches generate response).
  static String canonicalAudioPathForLemma(int lemmaId) =>
      '/assets/audio/$lemmaId.mp3';

  /// Play lemma audio: `GET /lemma-audio/{id}`.
  ///
  /// When [hasKnownAudioPath] is false (client has no `audio_path` yet), runs
  /// [POST /lemma-audio/generate] first so the file exists before AVPlayer opens
  /// the URL — same effective path as long-press, avoids slow/blocking cold GET
  /// from the media stack. When true, GET only (file should already exist on server).
  static Future<bool> playLemma({
    required AudioPlayer player,
    required int lemmaId,
    required bool hasKnownAudioPath,
    String? term,
    String? description,
    String? languageCode,
    bool useTermOverrideWhenGenerating = false,
    VoidCallback? onPlayStart,
    VoidCallback? onPlaybackComplete,
  }) async {
    if (!tryAcquirePlay(lemmaId)) return false;
    try {
      await player.stop();
      if (!hasKnownAudioPath) {
        final gen = await generateAudio(
          lemmaId: lemmaId,
          term: term,
          description: description,
          languageCode: languageCode,
          useTermOverride: useTermOverrideWhenGenerating,
        );
        if (gen['success'] != true) {
          releasePlay(lemmaId);
          return false;
        }
      }
      await player.play(
        UrlSource(
          getPlaybackUrl(lemmaId),
          mimeType: lemmaAudioMimeType,
        ),
      );
      onPlayStart?.call();
      unawaited(
        player.onPlayerComplete.first.then((_) {
          releasePlay(lemmaId);
          onPlaybackComplete?.call();
        }),
      );
      return true;
    } catch (e, st) {
      releasePlay(lemmaId);
      if (kDebugMode) {
        debugPrint('LemmaAudioService.playLemma error: $e\n$st');
      }
      return false;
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
    bool useTermOverride = false,
  }) async {
    try {
      final normalizedTerm = term?.trim();
      final shouldSendTermOverride =
          useTermOverride && normalizedTerm != null && normalizedTerm.isNotEmpty;
      final body = <String, dynamic>{
        'lemma_id': lemmaId,
      };
      if (shouldSendTermOverride) {
        body['term'] = normalizedTerm;
      }
      if (description != null) {
        body['description'] = description;
      }
      if (languageCode != null) {
        body['language_code'] = languageCode;
      }

      final response = await ApiClient().postBytesWithHeaders(
        '/lemma-audio/generate',
        body: body,
      );
      final ttsInputBase64 = response.headers['x-tts-input-text-base64'];
      String? ttsInputText;
      if (ttsInputBase64 != null && ttsInputBase64.isNotEmpty) {
        try {
          ttsInputText = utf8.decode(base64Decode(ttsInputBase64));
        } catch (_) {
          ttsInputText = null;
        }
      }
      final audioUrl = '/assets/audio/$lemmaId.mp3';
      return {
        'success': true,
        'audioUrl': audioUrl,
        'ttsInputText': ttsInputText,
        'termOverrideSent': shouldSendTermOverride ? normalizedTerm : null,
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

