import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/core/api/api_client.dart';

/// Result of a `playLemma` call when the server actually ran TTS.
typedef GeneratedAudio = ({
  String audioUrl,
  String? ttsInputText,
  String? termOverrideSent,
});

/// Service for retrieving and playing lemma audio.
///
/// Single flow: every play hits `POST /lemma-audio/generate`, which is smart
/// about skip-if-exists (no TTS when the file is already on disk and `force`
/// is false). The returned bytes feed a [BytesSource] so [AudioPlayer] never
/// has to wait on a slow URL fetch — Dart's HTTP client handles the (sometimes
/// 1–3 s) generation, then audio start is instant.
class LemmaAudioService {
  static const String _audioMimeType = 'audio/mpeg';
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
  static bool isLemmaCurrentlyPlaying(int lemmaId) => _activeLemmaId == lemmaId;

  static String audioPathFor(int lemmaId, {String? preferred}) {
    final trimmed = preferred?.trim() ?? '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('/assets/')) {
      return trimmed;
    }
    return '/assets/audio/$lemmaId.mp3';
  }

  /// Plays the lemma's audio. Always fetches via `POST /lemma-audio/generate`
  /// (skip-if-exists on the server unless [forceRegenerate]) and plays the
  /// returned bytes through a [BytesSource].
  ///
  /// [onAudioBackfilled] fires after playback ends if the caller's
  /// [audioPath] was empty, so the lemma model can be updated without
  /// disturbing in-flight playback.
  ///
  /// Returns [GeneratedAudio] when the server actually ran TTS (so callers
  /// like the admin tooltip can read the spoken text); null when the file
  /// was already on disk.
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
    final trimmed = audioPath?.trim() ?? '';
    if (!forceRegenerate &&
        (trimmed.startsWith('http://') || trimmed.startsWith('https://'))) {
      await _playUrl(trimmed, lemmaId);
      return null;
    }
    final audio = await _fetchAudio(
      lemmaId: lemmaId,
      term: term,
      description: description,
      languageCode: languageCode,
      useTermOverride: useTermOverride,
      force: forceRegenerate,
    );
    await _play(audio.bytes, lemmaId);
    if (trimmed.isEmpty) {
      onAudioBackfilled?.call(audioPathFor(lemmaId, preferred: audioPath));
    }
    return audio.ttsInputText == null && audio.termOverrideSent == null
        ? null
        : (
            audioUrl: audioPathFor(lemmaId, preferred: audioPath),
            ttsInputText: audio.ttsInputText,
            termOverrideSent: audio.termOverrideSent,
          );
  }

  static Future<
          ({Uint8List bytes, String? ttsInputText, String? termOverrideSent})>
      _fetchAudio({
    required int lemmaId,
    String? term,
    String? description,
    String? languageCode,
    bool useTermOverride = false,
    bool force = false,
  }) async {
    final normalizedTerm = term?.trim();
    final shouldSendTermOverride =
        useTermOverride && normalizedTerm != null && normalizedTerm.isNotEmpty;
    final body = <String, dynamic>{'lemma_id': lemmaId, 'force': force};
    if (shouldSendTermOverride) body['term'] = normalizedTerm;
    if (description != null) body['description'] = description;
    if (languageCode != null) body['language_code'] = languageCode;

    final response = await ApiClient().postBytesWithHeaders(
      '/lemma-audio/generate',
      body: body,
    );
    final contentType = response.headers['content-type'] ?? '';
    if (response.statusCode == 202 ||
        contentType.contains('application/json')) {
      final decoded =
          jsonDecode(utf8.decode(response.bytes)) as Map<String, dynamic>;
      final jobId = decoded['job_id'] as String?;
      if (jobId == null || jobId.isEmpty) {
        throw StateError('lemma-audio generate returned JSON without job_id');
      }
      final audioUrl = await _pollAudioJob(jobId);
      final urlBytes =
          await ApiClient().getBytesFromUrl(audioUrl, skipAuth: true);
      return (
        bytes: Uint8List.fromList(urlBytes),
        ttsInputText: null,
        termOverrideSent: shouldSendTermOverride ? normalizedTerm : null,
      );
    }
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
      bytes: Uint8List.fromList(response.bytes),
      ttsInputText: ttsInputText,
      termOverrideSent: shouldSendTermOverride ? normalizedTerm : null,
    );
  }

  static Future<String> _pollAudioJob(
    String jobId, {
    int maxAttempts = 120,
    Duration pollInterval = const Duration(milliseconds: 500),
  }) async {
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      await Future.delayed(pollInterval);
      final statusData = await ApiClient().get('/lemma-audio/status/$jobId')
          as Map<String, dynamic>;
      final jobStatus = statusData['status'] as String?;
      if (jobStatus == 'completed') {
        final result = statusData['result'] as Map<String, dynamic>?;
        final audioUrl = result?['audio_url'] as String?;
        if (audioUrl != null && audioUrl.isNotEmpty) {
          return audioUrl;
        }
        throw StateError('Audio job completed without audio_url');
      }
      if (jobStatus == 'failed') {
        throw StateError(
            statusData['error'] as String? ?? 'Audio generation failed');
      }
    }
    throw TimeoutException('Audio generation timed out');
  }

  static Future<void> _playUrl(String url, int lemmaId) async {
    _ensureListener();
    _resolve();

    final completer = Completer<void>();
    _completer = completer;
    _activeLemmaId = lemmaId;
    playingLemmaIdNotifier.value = lemmaId;

    try {
      await _player.play(UrlSource(url)).timeout(_playStartTimeout);
    } catch (e, st) {
      if (!identical(_completer, completer)) return completer.future;
      if (kDebugMode) {
        debugPrint('LemmaAudioService.play url error: $e\n$st');
      }
      _resolve(error: e);
    }
    return completer.future;
  }

  static Future<void> _play(Uint8List bytes, int lemmaId) async {
    _ensureListener();
    _resolve(); // interrupt prior session (not an error)

    final completer = Completer<void>();
    _completer = completer;
    _activeLemmaId = lemmaId;
    playingLemmaIdNotifier.value = lemmaId;

    try {
      await _player
          .play(BytesSource(bytes, mimeType: _audioMimeType))
          .timeout(_playStartTimeout);
    } catch (e, st) {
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

  /// Stops any currently playing lemma audio immediately. Safe to call when
  /// nothing is playing. Resolves the in-flight `playLemma` future so its
  /// caller's `if (!mounted) return;` guards run normally on the next
  /// microtask, then halts the platform player.
  static Future<void> stop() async {
    _resolve();
    await _player.stop();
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

  /// Regenerates a single lemma's audio on the server (force TTS, ignore any
  /// existing file). Used by background flows after a lemma's term changes.
  /// Throws on failure so callers can fail-soft per-lemma.
  static Future<void> regenerateAudio({
    required int lemmaId,
    String? term,
    String? description,
    String? languageCode,
    bool useTermOverride = false,
  }) async {
    await _fetchAudio(
      lemmaId: lemmaId,
      term: term,
      description: description,
      languageCode: languageCode,
      useTermOverride: useTermOverride,
      force: true,
    );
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
