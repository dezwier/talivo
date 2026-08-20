import 'dart:async';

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
  int _sessionEpoch = 0;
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
  ChatReplyModality replyModality = ChatReplyModality.text;
  String selectedCefr = chatDefaultCefrLevel;
  ChatOpener selectedOpener = chatDefaultOpener;

  ChatAudioHelper get audio => _audio;

  bool get sending =>
      starting || transcribing || awaitingReply || loadingConversation;

  bool _isStale(int epoch) => epoch != _sessionEpoch;

  /// Drop in-memory threads when the signed-in user changes.
  ///
  /// [ChatScreen] lives in an [IndexedStack], so this controller outlives
  /// logout. [setLanguage] would otherwise keep the previous user's list
  /// when the next account learns the same language.
  void clearSession() {
    _sessionEpoch++;
    _languageCode = null;
    conversations = const [];
    active = null;
    loadingList = false;
    starting = false;
    transcribing = false;
    awaitingReply = false;
    loadingConversation = false;
    recording = false;
    showComposer = false;
    errorMessage = null;
    unawaited(_audio.stop());
    notifyListeners();
  }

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

  void setRecording(bool value) {
    recording = value;
    notifyListeners();
  }

  Future<void> setLanguage(String? languageCode) async {
    final epoch = _sessionEpoch;
    final next = languageCode?.trim();
    if (next == null || next.isEmpty) {
      if (_isStale(epoch)) return;
      _languageCode = null;
      conversations = const [];
      active = null;
      errorMessage = null;
      notifyListeners();
      return;
    }
    if (next == _languageCode && conversations.isNotEmpty) return;
    if (_isStale(epoch)) return;
    _languageCode = next;
    active = null;
    showComposer = false;
    await refreshList();
  }

  Future<void> refreshList() async {
    final code = _languageCode;
    if (code == null) return;
    final epoch = _sessionEpoch;
    loadingList = true;
    errorMessage = null;
    notifyListeners();
    try {
      final rows = await _service.listConversations(code);
      if (_isStale(epoch)) return;
      conversations = rows;
    } on ApiException catch (e) {
      if (_isStale(epoch)) return;
      errorMessage = e.message;
    } catch (e) {
      if (_isStale(epoch)) return;
      errorMessage = e.toString();
    } finally {
      if (!_isStale(epoch)) {
        loadingList = false;
        notifyListeners();
      }
    }
  }

  Future<void> startConversation(
    ChatReplyModality modality, {
    ChatOpener opener = ChatOpener.agentTopic,
  }) async {
    final code = _languageCode;
    if (code == null || sending) return;
    final epoch = _sessionEpoch;
    selectedOpener = opener;
    replyModality = modality;
    showComposer = modality == ChatReplyModality.text;
    starting = true;
    errorMessage = null;
    notifyListeners();
    AiMessage? toPlay;
    try {
      final created = await _service.createConversation(
        languageCode: code,
        modality: modality == ChatReplyModality.voice ? 'voice' : 'text',
        cefrLevel: selectedCefr,
        opener: opener.apiValue,
      );
      if (_isStale(epoch)) return;
      active = created;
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
      if (_isStale(epoch)) return;
      errorMessage = e.message;
    } catch (e) {
      if (_isStale(epoch)) return;
      errorMessage = e.toString();
    } finally {
      if (!_isStale(epoch)) {
        starting = false;
        notifyListeners();
      }
    }
    if (toPlay != null && !_isStale(epoch)) {
      await playMessage(toPlay);
    }
  }

  Future<void> openConversation(int id) async {
    final epoch = _sessionEpoch;
    loadingConversation = true;
    errorMessage = null;
    notifyListeners();
    try {
      final detail = await _service.getConversation(id);
      if (_isStale(epoch)) return;
      active = detail;
      showComposer = false;
    } on ApiException catch (e) {
      if (_isStale(epoch)) return;
      errorMessage = e.message;
    } catch (e) {
      if (_isStale(epoch)) return;
      errorMessage = e.toString();
    } finally {
      if (!_isStale(epoch)) {
        loadingConversation = false;
        notifyListeners();
      }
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
    final epoch = _sessionEpoch;
    if (active == null) {
      await startConversation(
        ChatReplyModality.text,
        opener: ChatOpener.userFirst,
      );
    }
    if (_isStale(epoch)) return;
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
      if (_isStale(epoch)) return;
      active = turn.conversation;
      await refreshList();
    } on ApiException catch (e) {
      if (_isStale(epoch)) return;
      errorMessage = e.message;
      _dropPending(pending.id);
    } catch (e) {
      if (_isStale(epoch)) return;
      errorMessage = e.toString();
      _dropPending(pending.id);
    } finally {
      if (!_isStale(epoch)) {
        awaitingReply = false;
        notifyListeners();
      }
    }
  }

  Future<SendAudioOutcome> sendAudio(List<int> bytes,
      {String filename = 'speech.m4a'}) async {
    if (bytes.isEmpty) return SendAudioOutcome.empty;
    final epoch = _sessionEpoch;
    if (active == null) {
      if (sending) return SendAudioOutcome.failed;
      await startConversation(
        ChatReplyModality.voice,
        opener: ChatOpener.userFirst,
      );
    }
    if (_isStale(epoch)) return SendAudioOutcome.failed;
    final conversation = active;
    if (conversation == null || sending) return SendAudioOutcome.failed;
    replyModality = ChatReplyModality.voice;
    showComposer = false;
    transcribing = true;
    errorMessage = null;
    notifyListeners();
    AiMessage? toPlay;
    var outcome = SendAudioOutcome.sent;
    try {
      final userTurn = await _service.sendAudio(
        conversationId: conversation.id,
        bytes: bytes,
        filename: filename,
      );
      if (_isStale(epoch)) return SendAudioOutcome.failed;
      active = userTurn.conversation;
      transcribing = false;
      awaitingReply = true;
      notifyListeners();
      final reply = await _service.requestReply(
        conversationId: conversation.id,
        modality: 'voice',
      );
      if (_isStale(epoch)) return SendAudioOutcome.failed;
      active = reply.conversation;
      await refreshList();
      toPlay = reply.assistantMessage;
    } on ApiException catch (e) {
      if (_isStale(epoch)) return SendAudioOutcome.failed;
      if (isSilentRecordingMessage(e.message)) {
        outcome = SendAudioOutcome.empty;
      } else {
        errorMessage = e.message;
        outcome = SendAudioOutcome.failed;
      }
    } catch (e) {
      if (_isStale(epoch)) return SendAudioOutcome.failed;
      errorMessage = e.toString();
      outcome = SendAudioOutcome.failed;
    } finally {
      if (!_isStale(epoch)) {
        transcribing = false;
        awaitingReply = false;
        notifyListeners();
      }
    }
    if (toPlay != null && !_isStale(epoch)) {
      await playMessage(toPlay);
    }
    return outcome;
  }

  Future<void> playMessage(AiMessage message) async {
    if (message.isUser || active == null) return;
    final epoch = _sessionEpoch;
    final conversationId = active!.id;
    if (_audio.isPlaying(message.id)) {
      await _audio.stop();
      return;
    }
    try {
      final bytes = await _service.fetchAudio(
        conversationId: conversationId,
        messageId: message.id,
      );
      if (_isStale(epoch) || bytes.isEmpty) return;
      await _audio.playBytes(message.id, bytes);
      if (!_isStale(epoch) && !message.hasAudio) {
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
