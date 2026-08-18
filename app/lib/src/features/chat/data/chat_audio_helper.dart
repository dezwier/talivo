import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Playback for Chat TTS. Separate from lemma audio so lesson clips are not cut.
class ChatAudioHelper {
  ChatAudioHelper({AudioPlayer? player}) : _injectedPlayer = player;

  final AudioPlayer? _injectedPlayer;
  AudioPlayer? _lazyPlayer;
  StreamSubscription<void>? _completeSub;
  Completer<void>? _complete;
  int _ignoreComplete = 0;
  bool _configured = false;
  int? _playingMessageId;
  final ValueNotifier<int?> playingMessageId = ValueNotifier<int?>(null);

  AudioPlayer get _player => _injectedPlayer ?? (_lazyPlayer ??= AudioPlayer());

  bool isPlaying(int messageId) => _playingMessageId == messageId;

  Future<void> _ensureConfigured() async {
    if (_configured) return;
    _configured = true;
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig().build());
      await _player.setReleaseMode(ReleaseMode.stop);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('ChatAudioHelper.configure error: $e');
      }
    }
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (_ignoreComplete > 0) return;
      final pending = _complete;
      _complete = null;
      if (pending != null && !pending.isCompleted) {
        pending.complete();
      }
    });
  }

  Future<void> playBytes(int messageId, List<int> bytes) async {
    await _ensureConfigured();
    // Re-apply after the mic recorder has owned the iOS session, otherwise the
    // first TTS of a conversation is clipped.
    try {
      await AudioPlayer.global.setAudioContext(AudioContextConfig().build());
    } catch (_) {}
    await stop();
    _playingMessageId = messageId;
    playingMessageId.value = messageId;
    final pending = Completer<void>();
    _complete = pending;
    await _player.play(
      BytesSource(Uint8List.fromList(bytes), mimeType: 'audio/mpeg'),
    );
    await pending.future;
    if (_playingMessageId == messageId) {
      _playingMessageId = null;
      playingMessageId.value = null;
    }
  }

  Future<void> stop() async {
    _playingMessageId = null;
    playingMessageId.value = null;
    final pending = _complete;
    _complete = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
    final player = _injectedPlayer ?? _lazyPlayer;
    if (player == null) return;
    _ignoreComplete++;
    try {
      await player.stop();
      await Future<void>.delayed(Duration.zero);
    } catch (_) {
      // Stopping an idle player is not an error.
    } finally {
      _ignoreComplete--;
    }
  }

  Future<void> dispose() async {
    await stop();
    await _completeSub?.cancel();
    _completeSub = null;
    await _lazyPlayer?.dispose();
    playingMessageId.dispose();
  }
}
