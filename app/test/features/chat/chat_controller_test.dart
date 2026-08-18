import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/chat/data/chat_service.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';

class _FakeChatService extends ChatService {
  _FakeChatService() : super();

  final List<AiConversationSummary> summaries = [];
  AiConversationDetail? detail;
  int createCalls = 0;
  int textCalls = 0;

  @override
  Future<List<AiConversationSummary>> listConversations(String languageCode) async {
    return summaries;
  }

  @override
  Future<AiConversationDetail> createConversation({
    required String languageCode,
    required String modality,
  }) async {
    createCalls += 1;
    detail = AiConversationDetail(
      id: 1,
      languageCode: languageCode,
      cefrLevel: 'B1',
      title: 'Hello there',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      messages: [
        AiMessage(
          id: 10,
          role: 'assistant',
          text: 'Hello there',
          modality: modality,
          seq: 1,
          createdAt: DateTime.utc(2026, 1, 1),
          hasAudio: false,
        ),
      ],
    );
    summaries.add(
      AiConversationSummary(
        id: 1,
        languageCode: languageCode,
        cefrLevel: 'B1',
        title: 'Hello there',
        updatedAt: DateTime.utc(2026, 1, 1),
        preview: 'Hello there',
      ),
    );
    return detail!;
  }

  @override
  Future<AiMessageTurn> sendText({
    required int conversationId,
    required String text,
    required String modality,
  }) async {
    textCalls += 1;
    final existing = detail!;
    final user = AiMessage(
      id: 11,
      role: 'user',
      text: text,
      modality: modality,
      seq: 2,
      createdAt: DateTime.utc(2026, 1, 1),
      hasAudio: false,
    );
    final assistant = AiMessage(
      id: 12,
      role: 'assistant',
      text: 'Nice to meet you',
      modality: modality,
      seq: 3,
      createdAt: DateTime.utc(2026, 1, 1),
      hasAudio: false,
    );
    detail = existing.copyWith(messages: [...existing.messages, user, assistant]);
    return AiMessageTurn(
      conversation: detail!,
      userMessage: user,
      assistantMessage: assistant,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('startConversation then sendText appends both turns', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.text);

    expect(service.createCalls, 1);
    expect(controller.active?.messages, hasLength(1));
    expect(controller.active?.messages.first.role, 'assistant');

    await controller.sendText('Hi');
    expect(service.textCalls, 1);
    expect(controller.active?.messages, hasLength(3));
    expect(controller.active?.messages[1].text, 'Hi');
  });
}
