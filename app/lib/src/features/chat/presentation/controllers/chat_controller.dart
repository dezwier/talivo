import 'package:flutter/foundation.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/chat/data/chat_audio_helper.dart';
import 'package:archipelago/src/features/chat/data/chat_service.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';

enum ChatReplyModality { text, voice }

/// Owns Chat tab state. No [BuildContext].
class ChatController extends ChangeNotifier {
  ChatController({
    ChatService? service,
    ChatAudioHelper? audio,
  })  : _service = service ?? ChatService(),
        _audio = audio ?? ChatAudioHelper() {
    _audio.playingMessageId.addListener(notifyListeners);
  }

  final ChatService _service;
  final ChatAudioHelper _audio;

  String? _languageCode;
  List<AiConversationSummary> conversations = const [];
  AiConversationDetail? active;
  bool loadingList = false;
  bool sending = false;
  bool recording = false;
  bool showComposer = false;
  String? errorMessage;
  ChatReplyModality replyModality = ChatReplyModality.text;

  ChatAudioHelper get audio => _audio;

  void setRecording(bool value) {
    recording = value;
    notifyListeners();
  }

  Future<void> setLanguage(String? languageCode) async {
    final next = languageCode?.trim();
    if (next == null || next.isEmpty) {
      _languageCode = null;
      conversations = const [];
      active = null;
      errorMessage = null;
      notifyListeners();
      return;
    }
    if (next == _languageCode && conversations.isNotEmpty) return;
    _languageCode = next;
    active = null;
    showComposer = false;
    await refreshList();
  }

  Future<void> refreshList() async {
    final code = _languageCode;
    if (code == null) return;
    loadingList = true;
    errorMessage = null;
    notifyListeners();
    try {
      conversations = await _service.listConversations(code);
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      loadingList = false;
      notifyListeners();
    }
  }

  Future<void> startConversation(ChatReplyModality modality) async {
    final code = _languageCode;
    if (code == null || sending) return;
    replyModality = modality;
    showComposer = modality == ChatReplyModality.text;
    sending = true;
    errorMessage = null;
    notifyListeners();
    AiMessage? toPlay;
    try {
      active = await _service.createConversation(
        languageCode: code,
        modality: modality == ChatReplyModality.voice ? 'voice' : 'text',
      );
      await refreshList();
      final last =
          active?.messages.isNotEmpty == true ? active!.messages.last : null;
      if (modality == ChatReplyModality.voice && last != null && !last.isUser) {
        toPlay = last;
      }
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      sending = false;
      notifyListeners();
    }
    if (toPlay != null) {
      await playMessage(toPlay);
    }
  }

  Future<void> openConversation(int id) async {
    sending = true;
    errorMessage = null;
    notifyListeners();
    try {
      active = await _service.getConversation(id);
      showComposer = false;
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  void closeActive() {
    active = null;
    showComposer = false;
    recording = false;
    notifyListeners();
  }

  void setShowComposer(bool value) {
    showComposer = value;
    if (value) {
      replyModality = ChatReplyModality.text;
    }
    notifyListeners();
  }

  Future<void> sendText(String raw) async {
    final conversation = active;
    final text = raw.trim();
    if (conversation == null || text.isEmpty || sending) return;
    replyModality = ChatReplyModality.text;
    sending = true;
    errorMessage = null;
    notifyListeners();
    try {
      final turn = await _service.sendText(
        conversationId: conversation.id,
        text: text,
        modality: 'text',
      );
      active = turn.conversation;
      await refreshList();
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      sending = false;
      notifyListeners();
    }
  }

  Future<void> sendAudio(List<int> bytes, {String filename = 'speech.m4a'}) async {
    final conversation = active;
    if (conversation == null || bytes.isEmpty || sending) return;
    replyModality = ChatReplyModality.voice;
    showComposer = false;
    sending = true;
    errorMessage = null;
    notifyListeners();
    AiMessage? toPlay;
    try {
      final turn = await _service.sendAudio(
        conversationId: conversation.id,
        bytes: bytes,
        filename: filename,
      );
      active = turn.conversation;
      await refreshList();
      toPlay = turn.assistantMessage;
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      sending = false;
      notifyListeners();
    }
    if (toPlay != null) {
      await playMessage(toPlay);
    }
  }

  Future<void> playMessage(AiMessage message) async {
    if (message.isUser || active == null) return;
    try {
      final bytes = await _service.fetchAudio(
        conversationId: active!.id,
        messageId: message.id,
      );
      if (bytes.isEmpty) return;
      await _audio.playBytes(message.id, bytes);
      if (!message.hasAudio) {
        _markHasAudio(message.id);
      }
    } catch (_) {
      // Playback is optional; the transcript stays visible.
    }
  }

  void _markHasAudio(int messageId) {
    final current = active;
    if (current == null) return;
    active = current.copyWith(
      messages: [
        for (final m in current.messages)
          if (m.id == messageId) m.copyWith(hasAudio: true) else m,
      ],
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _audio.playingMessageId.removeListener(notifyListeners);
    _audio.dispose();
    super.dispose();
  }
}
