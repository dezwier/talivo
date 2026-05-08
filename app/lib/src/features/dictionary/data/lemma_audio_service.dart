import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/api_config.dart';

/// Service for retrieving and playing lemma audio recordings.
///
/// Single flow: [playLemma] streams `GET /lemma-audio/{id}`. The server
/// lazy-generates TTS on miss (per-lemma asyncio lock prevents duplicate work).
/// A fresh [AudioPlayer] is created per call and disposed when playback ends —
/// this avoids the audioplayers iOS race in `_completePrepared.firstWhere(...)`
/// that throws "Bad state: No element" when a player instance is reused.
class LemmaAudioService {
  /// MIME type for lemma audio (MP3). Pass to [UrlSource] so AVPlayer on Darwin
  /// can set the source correctly; otherwise playback may fail with "Unknown error".
  static const String lemmaAudioMimeType = 'audio/mpeg';

  static AudioPlayer? _activePlayer;
  static int? _activeLemmaId;

  /// Notifies when the globally active lemma playback changes (null = idle).
  ///
  /// Used by exercise UIs to disable taps while any lemma audio is loading or
  /// playing, without polling [isLemmaCurrentlyPlaying].
  static final ValueNotifier<int?> playingLemmaIdNotifier =
      ValueNotifier<int?>(null);

  static void _syncPlayingLemmaNotifier() {
    if (playingLemmaIdNotifier.value != _activeLemmaId) {
      playingLemmaIdNotifier.value = _activeLemmaId;
    }
  }

  /// True when this lemma is the currently active playback.
  static bool isLemmaCurrentlyPlaying(int lemmaId) => _activeLemmaId == lemmaId;

  /// Canonical client-side path after audio exists on the server.
  static String canonicalAudioPathForLemma(int lemmaId) =>
      '/assets/audio/$lemmaId.mp3';

  /// Stream and play `GET /lemma-audio/{id}`. Server lazy-generates TTS if the
  /// MP3 doesn't exist yet. Stops/disposes any previously playing lemma first.
  ///
  /// Returns true if playback started successfully.
  ///
  /// [onComplete] runs only after normal playback completion (natural end).
  /// [onPlaybackStopped] runs once when this session ends after a successful
  /// [play] start: natural completion or stream error.
  static Future<bool> playLemma(
    int lemmaId, {
    VoidCallback? onComplete,
    VoidCallback? onPlaybackStopped,
  }) async {
    if (_activeLemmaId == lemmaId) return false;
    await _stopActive();

    final player = AudioPlayer();
    _activePlayer = player;
    _activeLemmaId = lemmaId;
    _syncPlayingLemmaNotifier();

    try {
      await player.play(
        UrlSource(getPlaybackUrl(lemmaId), mimeType: lemmaAudioMimeType),
      );
      var sessionFinished = false;
      StreamSubscription<void>? sub;

      void finishSession({required bool naturalComplete}) {
        if (sessionFinished) return;
        sessionFinished = true;
        sub?.cancel();
        _retire(player, lemmaId);
        if (naturalComplete) onComplete?.call();
        onPlaybackStopped?.call();
      }

      sub = player.onPlayerComplete.listen(
        (_) => finishSession(naturalComplete: true),
        onError: (_) => finishSession(naturalComplete: false),
        cancelOnError: true,
      );
      return true;
    } catch (e, st) {
      _retire(player, lemmaId);
      if (kDebugMode) {
        debugPrint('LemmaAudioService.playLemma error: $e\n$st');
      }
      return false;
    }
  }

  static Future<void> _stopActive() async {
    final p = _activePlayer;
    _activePlayer = null;
    _activeLemmaId = null;
    _syncPlayingLemmaNotifier();
    if (p == null) return;
    try {
      await p.stop();
    } catch (_) {}
    try {
      await p.dispose();
    } catch (_) {}
  }

  static void _retire(AudioPlayer player, int lemmaId) {
    if (identical(_activePlayer, player)) {
      _activePlayer = null;
      _activeLemmaId = null;
      _syncPlayingLemmaNotifier();
    }
    unawaited(() async {
      try {
        await player.dispose();
      } catch (_) {}
    }());
  }

  /// Force-regenerate audio for a lemma via TTS (POST `/lemma-audio/generate`).
  /// Used by the admin long-press refresh; the lazy-gen path on GET is the
  /// normal flow.
  ///
  /// Returns a map with:
  /// - 'success': bool
  /// - 'audioUrl': String? (if successful) — the audio URL path
  /// - 'ttsInputText': String? (if successful) — the text sent to TTS
  /// - 'termOverrideSent': String? (if a term override was sent)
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
      final shouldSendTermOverride = useTermOverride &&
          normalizedTerm != null &&
          normalizedTerm.isNotEmpty;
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
      return {
        'success': true,
        'audioUrl': canonicalAudioPathForLemma(lemmaId),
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

  /// Playback URL for a lemma by ID. Streams the file via the API so it works
  /// when static `/assets` isn't reachable (e.g. worker vs web on Railway).
  /// Appends `api_key` query param when set, since AVPlayer cannot send custom
  /// headers.
  static String getPlaybackUrl(int lemmaId) {
    final base = '${ApiConfig.apiBaseUrl}/lemma-audio/$lemmaId';
    final key = ApiConfig.apiClientKey;
    if (key.isEmpty) return base;
    final separator = base.contains('?') ? '&' : '?';
    return '$base${separator}api_key=${Uri.encodeComponent(key)}';
  }

  /// Generate audio for all lemmas of a concept. Called after lemma jobs
  /// complete during the create flow.
  static Future<Map<String, dynamic>> generateAudioForConcept(
      int conceptId) async {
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
