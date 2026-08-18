import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Playback for Chat TTS. Separate from lemma audio so lesson clips are not cut.
class ChatAudioHelper {
  ChatAudioHelper({AudioPlayer? player}) : _player = player ?? AudioPlayer();

  final AudioPlayer _player;
  int? _playingMessageId;
  final ValueNotifier<int?> playingMessageId = ValueNotifier<int?>(null);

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
    await _player.stop();
  }

  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
