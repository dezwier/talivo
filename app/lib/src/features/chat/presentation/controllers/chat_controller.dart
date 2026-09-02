import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/chat/data/chat_audio_helper.dart';
import 'package:archipelago/src/features/chat/data/chat_recording_quality.dart';
import 'package:archipelago/src/features/chat/data/chat_service.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/domain/chat_cefr.dart';
import 'package:archipelago/src/features/chat/domain/chat_opener.dart';

enum ChatReplyModality { text, voice }

enum SendAudioOutcome { sent, empty, failed }

/// Owns Talks tab state. No [BuildContext].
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
  int _pendingSeq = -1;
  List<AiConversationSummary> conversations = const [];
  AiConversationDetail? active;
  bool loadingList = false;
  bool starting = false;
  bool transcribing = false;
  bool awaitingReply = false;
  bool loadingConversation = false;
  bool recording = false;
  bool showComposer = false;
  String? errorMessage;
  ChatReplyModality replyModality = ChatReplyModality.voice;
  String selectedCefr = chatDefaultCefrLevel;
  ChatOpener selectedOpener = chatDefaultOpener;

  ChatAudioHelper get audio => _audio;

  bool get sending =>
      starting || transcribing || awaitingReply || loadingConversation;

  void setSelectedCefr(String level) {
    if (level == selectedCefr || !chatCefrLevels.contains(level)) return;
    selectedCefr = level;
    notifyListeners();
  }

  void setSelectedOpener(ChatOpener opener) {
    if (opener == selectedOpener) return;
    selectedOpener = opener;
    notifyListeners();
  }

  void setReplyModality(ChatReplyModality modality) {
    if (replyModality == modality) return;
    replyModality = modality;
    notifyListeners();
  }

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

  Future<void> startConversation(
    ChatReplyModality modality, {
    ChatOpener opener = ChatOpener.agentTopic,
    String? topic,
    String? context,
    String? cefrLevel,
  }) async {
    final code = _languageCode;
    if (code == null || sending) return;
    selectedOpener = opener;
    replyModality = modality;
    showComposer = modality == ChatReplyModality.text;
    starting = true;
    errorMessage = null;
    notifyListeners();
    AiMessage? toPlay;
    try {
      final level = cefrLevel ?? selectedCefr;
      if (chatCefrLevels.contains(level)) selectedCefr = level;
      active = await _service.createConversation(
        languageCode: code,
        modality: modality == ChatReplyModality.voice ? 'voice' : 'text',
        cefrLevel: selectedCefr,
        opener: opener.apiValue,
        topic: topic,
        context: context,
      );
      await refreshList();
      final last =
          active?.messages.isNotEmpty == true ? active!.messages.last : null;
      if (modality == ChatReplyModality.voice &&
          opener == ChatOpener.agentTopic &&
          last != null &&
          !last.isUser) {
        toPlay = last;
      }
    } on ApiException catch (e) {
      errorMessage = e.message;
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      starting = false;
      notifyListeners();
    }
    if (toPlay != null) {
      await playMessage(toPlay);
    }
  }

  Future<void> openConversation(int id) async {
    loadingConversation = true;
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
      loadingConversation = false;
      notifyListeners();
    }
  }

  void closeActive() {
    active = null;
    showComposer = false;
    recording = false;
    starting = false;
    transcribing = false;
    awaitingReply = false;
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
    final text = raw.trim();
    if (text.isEmpty || sending) return;
    if (active == null) {
      await startConversation(
        ChatReplyModality.text,
        opener: ChatOpener.userFirst,
        cefrLevel: selectedCefr,
      );
    }
    final conversation = active;
    if (conversation == null || sending) return;
    replyModality = ChatReplyModality.text;
    errorMessage = null;
    final pending = _pendingUserMessage(text, 'text');
    active = conversation.withAppended(pending);
    awaitingReply = true;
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
      _dropPending(pending.id);
    } catch (e) {
      errorMessage = e.toString();
      _dropPending(pending.id);
    } finally {
      awaitingReply = false;
      notifyListeners();
    }
  }

  Future<SendAudioOutcome> sendAudio(List<int> bytes,
      {String filename = 'speech.m4a'}) async {
    if (bytes.isEmpty) return SendAudioOutcome.empty;
    if (active == null) {
      if (sending) return SendAudioOutcome.failed;
      await startConversation(
        ChatReplyModality.voice,
        opener: ChatOpener.userFirst,
        cefrLevel: selectedCefr,
      );
    }
    final conversation = active;
    if (conversation == null || sending) return SendAudioOutcome.failed;
    replyModality = ChatReplyModality.voice;
    showComposer = false;
    transcribing = true;
    errorMessage = null;
    notifyListeners();
    var outcome = SendAudioOutcome.sent;
    const inflightAssistantId = -2;
    try {
      await for (final event in _service.sendAudioTurn(
        conversationId: conversation.id,
        bytes: bytes,
        filename: filename,
      )) {
        if (event.type == 'transcript' && event.userMessage != null) {
          transcribing = false;
          awaitingReply = true;
          final current = active;
          if (current != null) {
            active = current.withAppended(event.userMessage!);
          }
          notifyListeners();
        }
        if (event.type == 'audio_chunk' &&
            event.audioBytes != null &&
            event.audioBytes!.isNotEmpty) {
          unawaited(_audio.playOrEnqueue(
            inflightAssistantId,
            event.audioBytes!,
            mimeType: event.audioMime,
          ));
        }
        if (event.type == 'done') {
          awaitingReply = false;
          transcribing = false;
          final userMsg = event.userMessage;
          final assistantMsg = event.assistantMessage;
          final current = active;
          if (current != null && userMsg != null && assistantMsg != null) {
            final history =
                current.messages.where((m) => m.id != userMsg.id).toList();
            active = current.copyWith(
              title: event.conversation?.title ?? current.title,
              updatedAt: event.conversation?.updatedAt ?? current.updatedAt,
              messages: [...history, userMsg, assistantMsg],
            );
          }
          await refreshList();
          notifyListeners();
        }
      }
    } on ApiException catch (e) {
      if (isSilentRecordingMessage(e.message)) {
        outcome = SendAudioOutcome.empty;
      } else {
        errorMessage = e.message;
        outcome = SendAudioOutcome.failed;
      }
    } catch (e) {
      errorMessage = e.toString();
      outcome = SendAudioOutcome.failed;
    } finally {
      transcribing = false;
      awaitingReply = false;
      notifyListeners();
    }
    return outcome;
  }

  Future<void> playMessage(AiMessage message) async {
    if (message.isUser || active == null) return;
    if (_audio.isPlaying(message.id)) {
      await _audio.stop();
      return;
    }
    try {
      List<int>? bytes;
      var mimeType = message.audioMime ?? 'audio/mpeg';
      if (message.audioBase64 != null && message.audioBase64!.isNotEmpty) {
        try {
          bytes = base64Decode(message.audioBase64!);
        } catch (_) {
          bytes = null;
        }
      }
      bytes ??= await _service.fetchAudio(
        conversationId: active!.id,
        messageId: message.id,
      );
      if (bytes.isEmpty) return;
      await _audio.playBytes(message.id, bytes, mimeType: mimeType);
      if (!message.hasAudio) {
        _markHasAudio(message.id);
      }
    } catch (_) {
      // Playback is optional; the transcript stays visible.
    }
  }

  AiMessage _pendingUserMessage(String text, String modality) {
    _pendingSeq -= 1;
    return AiMessage(
      id: _pendingSeq,
      role: 'user',
      text: text,
      modality: modality,
      seq: (active?.messages.length ?? 0) + 1,
      createdAt: DateTime.now().toUtc(),
      hasAudio: false,
    );
  }

  void _dropPending(int pendingId) {
    final current = active;
    if (current == null) return;
    active = current.copyWith(
      messages: current.messages.where((m) => m.id != pendingId).toList(),
    );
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
