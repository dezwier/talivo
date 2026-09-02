import 'dart:convert';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';

class ChatService {
  ChatService({ApiClient? client}) : _client = client ?? ApiClient();

  final ApiClient _client;

  Future<List<AiConversationSummary>> listConversations(
      String languageCode) async {
    final data = await _client.get(
      '/conversations',
      queryParameters: {'language_code': languageCode},
    ) as Map<String, dynamic>;
    final items = data['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(AiConversationSummary.fromJson)
        .toList();
  }

  Future<AiConversationDetail> createConversation({
    required String languageCode,
    required String modality,
    required String cefrLevel,
    required String opener,
    String? topic,
    String? context,
  }) async {
    final trimmedTopic = topic?.trim();
    final trimmedContext = context?.trim();
    final data = await _client.post(
      '/conversations',
      body: {
        'language_code': languageCode,
        'modality': modality,
        'cefr_level': cefrLevel,
        'opener': opener,
        if (trimmedTopic != null && trimmedTopic.isNotEmpty) 'topic': trimmedTopic,
        if (trimmedContext != null && trimmedContext.isNotEmpty)
          'context': trimmedContext,
      },
    ) as Map<String, dynamic>;
    return AiConversationDetail.fromJson(data);
  }

  Future<AiConversationDetail> getConversation(int id) async {
    final data =
        await _client.get('/conversations/$id') as Map<String, dynamic>;
    return AiConversationDetail.fromJson(data);
  }

  Future<AiMessageTurn> sendText({
    required int conversationId,
    required String text,
    required String modality,
  }) async {
    final data = await _client.post(
      '/conversations/$conversationId/messages',
      body: {
        'text': text,
        'modality': modality,
      },
    ) as Map<String, dynamic>;
    return AiMessageTurn.fromJson(data);
  }

  Future<AiUserTurn> sendAudio({
    required int conversationId,
    required List<int> bytes,
    required String filename,
  }) async {
    final data = await _client.postMultipart(
      '/conversations/$conversationId/audio',
      files: {
        'audio': (bytes: bytes, filename: filename),
      },
    ) as Map<String, dynamic>;
    return AiUserTurn.fromJson(data);
  }

  Stream<ChatAudioTurnEvent> sendAudioTurn({
    required int conversationId,
    required List<int> bytes,
    required String filename,
  }) async* {
    await for (final event in _client.postMultipartNdjson(
      '/conversations/$conversationId/audio-turn',
      files: {
        'audio': (bytes: bytes, filename: filename),
      },
    )) {
      yield _audioTurnEvent(event);
    }
  }

  Future<AiAssistantTurn> requestReply({
    required int conversationId,
    required String modality,
  }) async {
    final data = await _client.post(
      '/conversations/$conversationId/reply',
      body: {'modality': modality},
    ) as Map<String, dynamic>;
    return AiAssistantTurn.fromJson(data);
  }

  Future<List<int>> fetchAudio({
    required int conversationId,
    required int messageId,
  }) {
    return _client.getBytes(
      '/conversations/$conversationId/messages/$messageId/audio',
    );
  }
}

ChatAudioTurnEvent _audioTurnEvent(Map<String, dynamic> json) {
  final type = json['type'] as String? ?? '';
  if (type == 'error') {
    throw ApiException(json['message'] as String? ?? 'Voice turn failed');
  }
  return ChatAudioTurnEvent(
    type: type,
    text: json['text'] as String?,
    userMessage: _maybeMessage(json['user_message']),
    assistantMessage: _maybeMessage(json['assistant_message']),
    conversation: _maybeConversation(json['conversation']),
    audioBytes: _decodeAudio(json['audio_base64'] as String?),
    audioMime: json['audio_mime'] as String? ?? 'audio/mpeg',
    errorMessage: json['message'] as String?,
  );
}

AiMessage? _maybeMessage(Object? raw) {
  if (raw is Map<String, dynamic>) return AiMessage.fromJson(raw);
  return null;
}

AiConversationDetail? _maybeConversation(Object? raw) {
  if (raw is Map<String, dynamic>) {
    return AiConversationDetail.fromJson({
      ...raw,
      'messages': raw['messages'] ?? const [],
    });
  }
  return null;
}

List<int>? _decodeAudio(String? encoded) {
  if (encoded == null || encoded.isEmpty) return null;
  try {
    return base64Decode(encoded);
  } catch (_) {
    return null;
  }
}
