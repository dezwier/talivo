import 'package:archipelago/src/core/api/api_client.dart';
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
  }) async {
    final data = await _client.post(
      '/conversations',
      body: {
        'language_code': languageCode,
        'modality': modality,
        'cefr_level': cefrLevel,
        'opener': opener,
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
