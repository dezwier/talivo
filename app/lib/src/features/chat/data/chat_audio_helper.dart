import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Playback for Chat TTS. Separate from lemma audio so lesson clips are not cut.
class ChatAudioHelper {
  ChatAudioHelper({AudioPlayer? player}) : _injectedPlayer = player;

  final AudioPlayer? _injectedPlayer;
  AudioPlayer? _lazyPlayer;
  int? _playingMessageId;
  final ValueNotifier<int?> playingMessageId = ValueNotifier<int?>(null);

  AudioPlayer get _player => _injectedPlayer ?? (_lazyPlayer ??= AudioPlayer());

  bool isPlaying(int messageId) => _playingMessageId == messageId;

  Future<void> playBytes(int messageId, List<int> bytes) async {
    await stop();
    _playingMessageId = messageId;
    playingMessageId.value = messageId;
    await _player.play(
      BytesSource(Uint8List.fromList(bytes), mimeType: 'audio/mpeg'),
    );
    await _player.onPlayerComplete.first;
    if (_playingMessageId == messageId) {
      _playingMessageId = null;
      playingMessageId.value = null;
    }
  }

  Future<void> stop() async {
    _playingMessageId = null;
    playingMessageId.value = null;
    final player = _injectedPlayer ?? _lazyPlayer;
    if (player != null) {
      await player.stop();
    }
  }

  Future<void> dispose() async {
    await stop();
    await _lazyPlayer?.dispose();
    playingMessageId.dispose();
  }
}
