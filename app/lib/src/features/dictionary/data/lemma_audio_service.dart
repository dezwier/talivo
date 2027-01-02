import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/data/clip_store.dart';

/// Result of a `playLemma` call when the server actually ran TTS.
typedef GeneratedAudio = ({
  String audioUrl,
  String? ttsInputText,
  String? termOverrideSent,
});

/// Service for retrieving and playing lemma audio.
///
/// Clips are kept in memory and on the device ([ClipStore]), under the path they were fetched
/// for. A clip that is not kept is downloaded by the app (a CDN `https://` path), or made first
/// (`POST /lemma-audio/generate`, skip-if-exists unless `force`). The player only ever gets a file
/// on the device ([ClipStore.playable]), never a link: the iOS player waits without end on a link
/// that does not answer, and plays no clip after it.
///
/// Native start/stop is serialized, but waiting for a clip to
/// *finish* is not — otherwise the next lesson card would sit silent until
/// the previous clip's `onPlayerComplete` (often seconds later). Every native call has a time
/// limit: a player that does not answer is replaced ([_replacePlayer]).
class LemmaAudioService {
  static const String _audioMimeType = 'audio/mpeg';
  static const Duration _playCompleteTimeout = Duration(seconds: 15);
  static const Duration _downloadTimeout = Duration(seconds: 12);

  /// How long the player gets to start a clip, and to answer any other call; tests shorten them.
  @visibleForTesting
  static Duration playStartTimeout = const Duration(seconds: 4);
  @visibleForTesting
  static Duration stopTimeout = const Duration(seconds: 2);

  static AudioPlayer _player = AudioPlayer();

  /// Whether [_player] was asked to play anything: one that was not has nothing to stop.
  static bool _playerUsed = false;
  static final List<StreamSubscription<void>> _listeners = [];
  static Completer<void>? _completer;
  static int? _activeLemmaId;

  /// Bumped on every [playLemma] / [stop] so a superseded fetch or a delayed
  /// `onPlayerComplete` from an interrupted clip cannot own the new session.
  static int _epoch = 0;

  /// While > 0, `onPlayerComplete` is ignored (native `stop()` emits it).
  static int _ignoreComplete = 0;

  /// Serializes native player calls so unawaited [stop] cannot halt a play
  /// that started on the next lesson card.
  static Future<void> _playerChain = Future.value();

  static const int _maxCachedClips = 24;
  static final LinkedHashMap<int, ({String url, Uint8List bytes})> _bytesCache =
      LinkedHashMap<int, ({String url, Uint8List bytes})>();
  static final Map<(int, String), Future<Uint8List>> _inflightBytes =
      <(int, String), Future<Uint8List>>{};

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

  /// Plays, in place of the real player, what [playLemma] would play; set in tests.
  @visibleForTesting
  static Future<void> Function(Source source)? debugPlaySource;

  /// What a clip is kept under: [audioPath] without its host, which differs between builds. The
  /// API has a clip per spoken text, so another path or `?v=` is another clip. '' when there is
  /// none: also for the stand-in [audioPathFor] hands a card that had no path.
  static String _clipUrl(int lemmaId, String audioPath) {
    if (audioPath.isEmpty || audioPath == '/assets/audio/$lemmaId.mp3') return '';
    final uri = Uri.tryParse(audioPath);
    if (uri == null) return audioPath;
    return uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;
  }

  static String _storeName(int lemmaId) => ClipStore.nameOf('lemma', '$lemmaId');

  /// Forgets the clips in memory, as a restart does; for tests.
  @visibleForTesting
  static void debugForgetClips() {
    _bytesCache.clear();
    _clipBytes.clear();
  }

  /// Plays the lemma's audio.
  ///
  /// A clip of [audioPath] in memory or on the device plays from there; without one, a CDN URL
  /// is downloaded. Otherwise `POST /lemma-audio/generate` (skip-if-exists unless
  /// [forceRegenerate]).
  ///
  /// [onAudioBackfilled] fires after playback ends if the caller's
  /// [audioPath] was empty, so the lemma model can be updated without
  /// disturbing in-flight playback.
  ///
  /// Returns [GeneratedAudio] when the server actually ran TTS (so callers
  /// like the admin tooltip can read the spoken text); null when the file
  /// was already on disk / CDN.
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
    final epoch = ++_epoch;
    _resolve();
    _activeLemmaId = lemmaId;
    playingLemmaIdNotifier.value = lemmaId;
    final trimmed = audioPath?.trim() ?? '';
    final url = _clipUrl(lemmaId, trimmed);
    try {
      if (forceRegenerate) {
        final audio = await _fetchAudio(
          lemmaId: lemmaId,
          term: term,
          description: description,
          languageCode: languageCode,
          useTermOverride: useTermOverride,
          force: true,
        );
        if (epoch != _epoch) return null;
        await _keepBytes(lemmaId, url, audio.bytes);
        await _playClip(audio.bytes, lemmaId, epoch);
        return audio.ttsInputText == null && audio.termOverrideSent == null
            ? null
            : (
                audioUrl: audioPathFor(lemmaId, preferred: audioPath),
                ttsInputText: audio.ttsInputText,
                termOverrideSent: audio.termOverrideSent,
              );
      }

      final cached = _cachedBytes(lemmaId, url);
      if (cached != null) {
        await _playClip(cached, lemmaId, epoch);
        return null;
      }

      final inflight = _inflightBytes[(lemmaId, url)];
      if (inflight != null) {
        final bytes = await inflight;
        if (epoch != _epoch) return null;
        await _playClip(bytes, lemmaId, epoch);
        return null;
      }

      final bytes = await _bytesForLemma(
        lemmaId: lemmaId,
        audioPath: trimmed,
        term: term,
        description: description,
        languageCode: languageCode,
        useTermOverride: useTermOverride,
        force: false,
      );
      if (epoch != _epoch) return null;
      await _playClip(bytes, lemmaId, epoch);
      if (trimmed.isEmpty) {
        onAudioBackfilled?.call(audioPathFor(lemmaId, preferred: audioPath));
      }
      return null;
    } catch (e) {
      if (epoch == _epoch) _resolve(error: e);
      rethrow;
    }
  }

  /// What [playingLemmaIdNotifier] holds while a clip of no lemma plays ([playResolved]).
  static const int otherClipId = -1;

  /// Plays, in place of the real player, the URL [playResolved] would play; set in tests.
  @visibleForTesting
  static Future<void> Function(String url)? debugPlayUrl;

  /// The clips [playResolved] played last, by URL: a replay does not download again.
  static final _clipBytes = <String, Uint8List>{};
  static const _maxClips = 80;

  /// Plays a clip that belongs to no lemma (a theory card's example), on the same player: the tap
  /// claims the player at once (it stops whatever plays, vocab buttons wait), then [resolveUrl]
  /// gives the clip's absolute URL (it may be made first). A [stop] or a newer play meanwhile (the
  /// learner moved on) wins: the clip is then not played. Completes when the clip ends; throws
  /// when it cannot be had or played.
  ///
  /// With [keepAs] (a [ClipStore] name, which says what is spoken) a clip kept on the device plays at
  /// once, and the link is not asked; without one, the clip is kept once it played. A kept clip that
  /// cannot be played is removed, and another is asked for.
  static Future<void> playResolved(Future<String> Function() resolveUrl, {String? keepAs}) async {
    final epoch = ++_epoch;
    void claim() {
      _activeLemmaId = otherClipId;
      playingLemmaIdNotifier.value = otherClipId;
    }

    _resolve();
    claim();
    try {
      final kept = keepAs == null ? null : await ClipStore.read(keepAs);
      if (epoch != _epoch) return;
      if (kept != null) {
        try {
          return await _playClip(kept, otherClipId, epoch);
        } catch (_) {
          await ClipStore.remove(keepAs!);
          if (epoch != _epoch) return;
          claim();
        }
      }
      final url = await resolveUrl();
      if (epoch != _epoch) return;
      if (debugPlayUrl case final debug?) {
        await debug(url);
        if (epoch == _epoch) _resolve();
        return;
      }
      if (kept != null) _clipBytes.remove(url); // it may be the clip that could not be played
      final bytes = await _resolvedBytes(url);
      await _playClip(bytes, otherClipId, epoch);
      if (keepAs != null) await ClipStore.write(keepAs, bytes, url: url);
    } catch (e) {
      if (epoch == _epoch) _resolve(error: e);
      rethrow;
    }
  }

  /// The clip at [url]: downloaded, then played from memory, since a clip the API serves itself
  /// (not the CDN) comes without byte ranges, and the iOS player does not play such a URL.
  static Future<Uint8List> _resolvedBytes(String url) async {
    final bytes = _clipBytes[url] ??= await _download(url);
    if (_clipBytes.length > _maxClips) _clipBytes.remove(_clipBytes.keys.first);
    return bytes;
  }

  /// Download or generate audio into the memory cache and onto the device without playing.
  ///
  /// Used so upcoming lesson cards (especially new cards that still need TTS)
  /// are ready before they appear. Returns a playable URL when one is known.
  static Future<String?> prefetchLemma({
    required int lemmaId,
    String? audioPath,
    String? term,
    String? description,
    String? languageCode,
    bool useTermOverride = false,
  }) async {
    if (lemmaId == 0) return null;
    final trimmed = audioPath?.trim() ?? '';
    try {
      await _bytesForLemma(
        lemmaId: lemmaId,
        audioPath: trimmed,
        term: term,
        description: description,
        languageCode: languageCode,
        useTermOverride: useTermOverride,
        force: false,
      );
      if (_isRemoteHttpUrl(trimmed)) return trimmed;
      return audioPathFor(lemmaId, preferred: audioPath);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('LemmaAudioService.prefetchLemma error: $e\n$st');
      }
      return null;
    }
  }

  static Uint8List? _cachedBytes(int lemmaId, String url) {
    final cached = _bytesCache[lemmaId];
    return cached != null && cached.url == url ? cached.bytes : null;
  }

  static void _putCachedBytes(int lemmaId, String url, Uint8List bytes) {
    _bytesCache.remove(lemmaId);
    _bytesCache[lemmaId] = (url: url, bytes: bytes);
    while (_bytesCache.length > _maxCachedClips) {
      _bytesCache.remove(_bytesCache.keys.first);
    }
  }

  /// A clip just fetched: kept in memory and on the device.
  static Future<void> _keepBytes(int lemmaId, String url, Uint8List bytes) {
    _putCachedBytes(lemmaId, url, bytes);
    return ClipStore.write(_storeName(lemmaId), bytes, url: url);
  }

  static Future<Uint8List> _bytesForLemma({
    required int lemmaId,
    required String audioPath,
    String? term,
    String? description,
    String? languageCode,
    bool useTermOverride = false,
    bool force = false,
  }) {
    final url = _clipUrl(lemmaId, audioPath);
    final key = (lemmaId, url);
    if (!force) {
      final cached = _cachedBytes(lemmaId, url);
      if (cached != null) return Future.value(cached);
      final inflight = _inflightBytes[key];
      if (inflight != null) return inflight;
    }

    final future = () async {
      // Without a path the API is asked first: the kept clip may say an older text.
      if (!force && url.isNotEmpty) {
        final stored = await ClipStore.read(_storeName(lemmaId), url: url);
        if (stored != null) {
          _putCachedBytes(lemmaId, url, stored);
          return stored;
        }
      }
      try {
        if (!force && _isRemoteHttpUrl(audioPath)) {
          final bytes = await _download(audioPath);
          await _keepBytes(lemmaId, url, bytes);
          return bytes;
        }
        final audio = await _fetchAudio(
          lemmaId: lemmaId,
          term: term,
          description: description,
          languageCode: languageCode,
          useTermOverride: useTermOverride,
          force: force,
        );
        await _keepBytes(lemmaId, url, audio.bytes);
        return audio.bytes;
      } catch (_) {
        // The API cannot be asked: any kept clip of the lemma is better than none.
        final stored = !force && url.isEmpty ? await ClipStore.read(_storeName(lemmaId)) : null;
        if (stored == null) rethrow;
        return stored;
      }
    }();

    _inflightBytes[key] = future;
    return future.whenComplete(() {
      if (identical(_inflightBytes[key], future)) {
        _inflightBytes.remove(key);
      }
    });
  }

  static bool _isRemoteHttpUrl(String path) =>
      path.startsWith('http://') || path.startsWith('https://');

  /// The clip at [url], within [_downloadTimeout]: a tap does not wait longer for a sound.
  static Future<Uint8List> _download(String url) async =>
      Uint8List.fromList(await ApiClient().getBytesFromUrl(url, skipAuth: true, timeout: _downloadTimeout));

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
    // The clip on the device is the one being replaced: not to be played again, also if this fails.
    if (force) {
      _bytesCache.remove(lemmaId);
      await ClipStore.remove(_storeName(lemmaId));
    }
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
      return (
        bytes: await _download(audioUrl),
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

  static Future<void> _playClip(Uint8List bytes, int lemmaId, int epoch) async {
    if (epoch != _epoch) return;
    if (debugPlaySource case final debug?) {
      await debug(BytesSource(bytes, mimeType: _audioMimeType));
      if (epoch == _epoch) _resolve();
      return;
    }
    final completer = Completer<void>();
    await _withPlayer(() async {
      if (epoch != _epoch) return;
      await _ensureConfigured();
      await _stopPlayerIgnoringComplete();
      if (epoch != _epoch) return;

      _completer = completer;
      _activeLemmaId = lemmaId;
      playingLemmaIdNotifier.value = lemmaId;

      try {
        await _start(DeviceFileSource((await ClipStore.playable(bytes)).path), epoch);
      } catch (e, st) {
        if (epoch != _epoch || !identical(_completer, completer)) return;
        if (kDebugMode) {
          debugPrint('LemmaAudioService.play error: $e\n$st');
        }
        // Nobody awaits [completer] on this path: the rethrow is the error the caller gets.
        completer.future.ignore();
        _resolve(error: e);
        rethrow;
      }
    });

    if (epoch != _epoch) return;
    try {
      await completer.future.timeout(_playCompleteTimeout);
    } on TimeoutException {
      if (epoch == _epoch && identical(_completer, completer)) {
        _resolve();
        unawaited(_withPlayer(_stopPlayerIgnoringComplete));
      }
    }
  }

  /// Starts [source]. A player that does not start it in time is replaced, and the other one is
  /// asked once, unless the learner moved on meanwhile.
  static Future<void> _start(Source source, int epoch) async {
    for (var attempt = 1;; attempt++) {
      await _ensureConfigured();
      _playerUsed = true;
      try {
        return await _player.play(source).timeout(playStartTimeout);
      } on TimeoutException {
        _replacePlayer();
        if (attempt == 2 || epoch != _epoch) rethrow;
      }
    }
  }

  /// A player that does not answer a call (its native side waits on a clip that never loads)
  /// answers none after it: another takes its place, and the old one is let go without waiting.
  static void _replacePlayer() {
    final old = _player;
    for (final listener in _listeners) {
      unawaited(listener.cancel());
    }
    _listeners.clear();
    _configureFuture = null;
    _playerUsed = false;
    _player = AudioPlayer();
    unawaited(old.dispose().then<void>((_) {}, onError: (Object _) {}));
  }

  static Future<T> _withPlayer<T>(Future<T> Function() op) {
    final previous = _playerChain;
    final gate = Completer<void>();
    _playerChain = gate.future;
    return previous.catchError((_) {}).then((_) => op()).whenComplete(() {
      if (!gate.isCompleted) gate.complete();
    });
  }

  static Future<void> _stopPlayerIgnoringComplete() async {
    if (!_playerUsed) return;
    _ignoreComplete++;
    try {
      await _player.stop().timeout(stopTimeout);
      // Let the complete event from this stop land while still ignored.
      await Future<void>.delayed(Duration.zero);
    } on TimeoutException {
      _replacePlayer();
    } catch (_) {
      // Stopping an idle player is not an error.
    } finally {
      _ignoreComplete--;
    }
  }

  static void _ensureListener() {
    if (_listeners.isNotEmpty) return;
    _listeners.add(_player.onPlayerComplete.listen((_) {
      if (_ignoreComplete > 0) return;
      _resolve();
    }));
    _listeners.add(_player.eventStream.listen(
      (_) {},
      onError: (Object e, [StackTrace? st]) {
        if (_ignoreComplete > 0) return;
        if (kDebugMode) {
          debugPrint('LemmaAudioService event error: $e');
        }
        _resolve(error: e);
      },
    ));
  }

  static Future<void>? _configureFuture;

  static Future<void> _ensureConfigured() {
    _ensureListener();
    return _configureFuture ??= _configurePlayer();
  }

  static Future<void> _configurePlayer() async {
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig().build()).timeout(stopTimeout);
      await _player.setReleaseMode(ReleaseMode.stop).timeout(stopTimeout);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('LemmaAudioService.configure error: $e\n$st');
      }
    }
  }

  /// Stops any currently playing lemma audio immediately. Safe to call when
  /// nothing is playing. Resolves the in-flight `playLemma` future so its
  /// caller's `if (!mounted) return;` guards run normally on the next
  /// microtask, then halts the platform player.
  ///
  /// Increments [_epoch] first so an in-flight CDN/generate fetch will not
  /// start playback after the user has already moved to the next card.
  static Future<void> stop() async {
    _epoch++;
    _resolve();
    if (!_playerUsed) return;
    await _ensureConfigured();
    await _withPlayer(_stopPlayerIgnoringComplete);
  }

  static void _resolve({Object? error}) {
    final c = _completer;
    _completer = null;
    _activeLemmaId = null;
    playingLemmaIdNotifier.value = null;
    if (c == null || c.isCompleted) return;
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
    final audio = await _fetchAudio(
      lemmaId: lemmaId,
      term: term,
      description: description,
      languageCode: languageCode,
      useTermOverride: useTermOverride,
      force: true,
    );
    // Replace the cached clip, or play keeps the old pronunciation.
    await _keepBytes(lemmaId, '', audio.bytes);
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
