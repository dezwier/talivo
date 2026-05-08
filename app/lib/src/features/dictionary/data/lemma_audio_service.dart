import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/constants/api_config.dart';

/// Result of a successful TTS generation request.
typedef GeneratedAudio = ({
  String audioUrl,
  String? ttsInputText,
  String? termOverrideSent,
});

/// Service for retrieving and playing lemma audio.
///
/// One shared [AudioPlayer] handles all playback. The single public play
/// method is [playLemma]: it generates TTS first when the lemma's
/// `audio_path` is empty (or [forceRegenerate] is true), notifies the caller
/// of the new URL via [onAudioBackfilled], then plays. Calling it for a new
/// lemma replaces the source, automatically interrupting whatever was playing.
class LemmaAudioService {
  // MIME hint so AVPlayer on Darwin sets the source correctly.
  static const String _audioMimeType = 'audio/mpeg';

  // Safety net for audioplayers `setSource` hangs (no `prepared` event ever
  // arrives on iOS, e.g. after a network blip immediately post-generation).
  static const Duration _playStartTimeout = Duration(seconds: 8);

  static final AudioPlayer _player = AudioPlayer();
  static bool _listening = false;
  static Completer<void>? _completer;
  static int? _activeLemmaId;

  /// Currently playing lemma id (null = idle). UIs listen to disable audio
  /// buttons while any lemma is loading or playing.
  static final ValueNotifier<int?> playingLemmaIdNotifier =
      ValueNotifier<int?>(null);

  /// True iff [lemmaId] is the currently active playback.
  static bool isLemmaCurrentlyPlaying(int lemmaId) =>
      _activeLemmaId == lemmaId;

  static String _audioPathFor(int lemmaId) => '/assets/audio/$lemmaId.mp3';

  /// Plays the lemma's audio. Calls `POST /lemma-audio/generate` only when
  /// strictly required ([forceRegenerate], or empty [audioPath] together with
  /// [useTermOverride] so we can pass an explicit term); otherwise the
  /// server's `GET /lemma-audio/{id}` lazy-generates on demand, which avoids
  /// a redundant TTS round-trip and the parent rebuild that competed with
  /// audioplayers' prepared event on the UI thread.
  ///
  /// [onAudioBackfilled] fires with the predictable storage URL once playback
  /// ends, so the caller can update its lemma model without disturbing the
  /// in-flight audio load.
  ///
  /// Returns the [GeneratedAudio] if [generateAudio] ran (else null), so
  /// callers that need TTS metadata (e.g. admin tooltip) can inspect it.
  /// The future resolves when playback ends naturally OR when interrupted by
  /// another [playLemma] call. Throws if generation or playback start fail.
  static Future<GeneratedAudio?> playLemma({
    required int lemmaId,
    String? audioPath,
    String? term,
    String? description,
    String? languageCode,
    bool useTermOverride = false,
    bool forceRegenerate = false,
    void Function(String url)? onAudioBackfilled,
  }) async {
    GeneratedAudio? generated;
    final trimmed = audioPath?.trim() ?? '';
    if (forceRegenerate || (trimmed.isEmpty && useTermOverride)) {
      generated = await generateAudio(
        lemmaId: lemmaId,
        term: term,
        description: description,
        languageCode: languageCode,
        useTermOverride: useTermOverride,
      );
    }
    await _play(lemmaId);
    if (trimmed.isEmpty) {
      onAudioBackfilled?.call(_audioPathFor(lemmaId));
    }
    return generated;
  }

  static Future<void> _play(int lemmaId) async {
    _ensureListener();
    _resolve(); // interrupt prior session (not an error)

    final completer = Completer<void>();
    _completer = completer;
    _activeLemmaId = lemmaId;
    playingLemmaIdNotifier.value = lemmaId;

    try {
      await _player
          .play(UrlSource(_playbackUrlFor(lemmaId), mimeType: _audioMimeType))
          .timeout(_playStartTimeout);
    } catch (e, st) {
      // If we've been preempted by another playLemma() call, audioplayers'
      // benign "Bad state: No element" from our abandoned setSource is
      // expected — the new session owns the player now.
      if (!identical(_completer, completer)) return completer.future;
      if (kDebugMode) {
        debugPrint('LemmaAudioService.play error: $e\n$st');
      }
      _resolve(error: e);
    }
    return completer.future;
  }

  static void _ensureListener() {
    if (_listening) return;
    _listening = true;
    _player.onPlayerComplete.listen((_) => _resolve());
    _player.eventStream.listen(
      (_) {},
      onError: (Object e, [StackTrace? st]) {
        if (kDebugMode) {
          debugPrint('LemmaAudioService event error: $e');
        }
        _resolve(error: e);
      },
    );
  }

  static void _resolve({Object? error}) {
    final c = _completer;
    if (c == null) return;
    _completer = null;
    _activeLemmaId = null;
    playingLemmaIdNotifier.value = null;
    if (c.isCompleted) return;
    if (error != null) {
      c.completeError(error);
    } else {
      c.complete();
    }
  }

  /// POST `/lemma-audio/generate` to (re)create TTS for a single lemma.
  /// Throws on failure.
  static Future<GeneratedAudio> generateAudio({
    required int lemmaId,
    String? term,
    String? description,
    String? languageCode,
    bool useTermOverride = false,
  }) async {
    final normalizedTerm = term?.trim();
    final shouldSendTermOverride =
        useTermOverride && normalizedTerm != null && normalizedTerm.isNotEmpty;
    final body = <String, dynamic>{'lemma_id': lemmaId};
    if (shouldSendTermOverride) body['term'] = normalizedTerm;
    if (description != null) body['description'] = description;
    if (languageCode != null) body['language_code'] = languageCode;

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
    return (
      audioUrl: _audioPathFor(lemmaId),
      ttsInputText: ttsInputText,
      termOverrideSent: shouldSendTermOverride ? normalizedTerm : null,
    );
  }

  // Streams via the API so it works when static `/assets` isn't reachable.
  // Appends `api_key` query param when set, since AVPlayer cannot send
  // custom headers.
  static String _playbackUrlFor(int lemmaId) {
    final base = '${ApiConfig.apiBaseUrl}/lemma-audio/$lemmaId';
    final key = ApiConfig.apiClientKey;
    if (key.isEmpty) return base;
    final separator = base.contains('?') ? '&' : '?';
    return '$base${separator}api_key=${Uri.encodeComponent(key)}';
  }

  /// Fire-and-forget bulk TTS generation for every lemma of a concept.
  /// Called after lemma jobs complete during the create flow.
  static Future<void> generateAudioForConcept(int conceptId) async {
    try {
      await ApiClient().post(
        '/lemma-audio/generate-for-concept',
        body: {'concept_id': conceptId},
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('LemmaAudioService.generateAudioForConcept error: $e\n$st');
      }
    }
  }
}
