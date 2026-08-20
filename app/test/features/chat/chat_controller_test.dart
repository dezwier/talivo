import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/chat/data/chat_service.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/domain/chat_opener.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';

AiMessage _msg({
  required int id,
  required String role,
  required String text,
  String modality = 'text',
  required int seq,
}) {
  return AiMessage(
    id: id,
    role: role,
    text: text,
    modality: modality,
    seq: seq,
    createdAt: DateTime.utc(2026, 1, 1),
    hasAudio: false,
  );
}

class _FakeChatService extends ChatService {
  _FakeChatService() : super();

  final List<AiConversationSummary> summaries = [];
  AiConversationDetail? detail;
  int createCalls = 0;
  int textCalls = 0;
  int audioCalls = 0;
  int replyCalls = 0;
  String? lastCefrLevel;
  String? lastOpener;
  Completer<AiMessageTurn>? pendingText;
  Completer<AiUserTurn>? pendingAudio;
  Completer<AiAssistantTurn>? pendingReply;
  Completer<List<AiConversationSummary>>? pendingList;

  @override
  Future<List<AiConversationSummary>> listConversations(
      String languageCode) async {
    if (pendingList != null) {
      return pendingList!.future;
    }
    return summaries;
  }

  @override
  Future<AiConversationDetail> createConversation({
    required String languageCode,
    required String modality,
    required String cefrLevel,
    required String opener,
  }) async {
    createCalls += 1;
    lastCefrLevel = cefrLevel;
    lastOpener = opener;
    final agentOpens = opener != 'user';
    detail = AiConversationDetail(
      id: 1,
      languageCode: languageCode,
      cefrLevel: cefrLevel,
      title: agentOpens ? 'Hello there' : null,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      messages: [
        if (agentOpens)
          _msg(
              id: 10,
              role: 'assistant',
              text: 'Hello there',
              modality: modality,
              seq: 1),
      ],
    );
    summaries.add(
      AiConversationSummary(
        id: 1,
        languageCode: languageCode,
        cefrLevel: cefrLevel,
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
    if (pendingText != null) {
      return pendingText!.future;
    }
    return _completeText(text, modality);
  }

  AiMessageTurn _completeText(String text, String modality) {
    final existing = detail!;
    final user =
        _msg(id: 11, role: 'user', text: text, modality: modality, seq: 2);
    final assistant = _msg(
      id: 12,
      role: 'assistant',
      text: 'Nice to meet you',
      modality: modality,
      seq: 3,
    );
    detail =
        existing.copyWith(messages: [...existing.messages, user, assistant]);
    return AiMessageTurn(
      conversation: detail!,
      userMessage: user,
      assistantMessage: assistant,
    );
  }

  @override
  Future<AiUserTurn> sendAudio({
    required int conversationId,
    required List<int> bytes,
    required String filename,
  }) async {
    audioCalls += 1;
    if (pendingAudio != null) {
      return pendingAudio!.future;
    }
    return _completeAudio();
  }

  AiUserTurn _completeAudio() {
    final existing = detail!;
    final user = _msg(
      id: 21,
      role: 'user',
      text: 'I walked to the market',
      modality: 'voice',
      seq: 2,
    );
    detail = existing.copyWith(messages: [...existing.messages, user]);
    return AiUserTurn(conversation: detail!, userMessage: user);
  }

  @override
  Future<AiAssistantTurn> requestReply({
    required int conversationId,
    required String modality,
  }) async {
    replyCalls += 1;
    if (pendingReply != null) {
      return pendingReply!.future;
    }
    return _completeReply(modality);
  }

  AiAssistantTurn _completeReply(String modality) {
    final existing = detail!;
    final assistant = _msg(
      id: 22,
      role: 'assistant',
      text: 'What did you buy?',
      modality: modality,
      seq: 3,
    );
    detail = existing.copyWith(messages: [...existing.messages, assistant]);
    return AiAssistantTurn(conversation: detail!, assistantMessage: assistant);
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
    expect(service.lastCefrLevel, 'B1');
    expect(service.lastOpener, 'agent');
    expect(controller.active?.cefrLevel, 'B1');
    expect(controller.active?.messages, hasLength(1));
    expect(controller.active?.messages.first.role, 'assistant');

    await controller.sendText('Hi');
    expect(service.textCalls, 1);
    expect(controller.active?.messages, hasLength(3));
    expect(controller.active?.messages[1].text, 'Hi');
  });

  test('sendText shows the user message before the assistant reply', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.text);
    service.pendingText = Completer<AiMessageTurn>();

    final future = controller.sendText('Hi');
    await Future<void>.delayed(Duration.zero);

    expect(controller.active?.messages.last.text, 'Hi');
    expect(controller.active?.messages.last.role, 'user');
    expect(controller.awaitingReply, isTrue);
    expect(
      controller.active?.messages.where((m) => m.role == 'assistant'),
      hasLength(1),
    );

    service.pendingText!.complete(service._completeText('Hi', 'text'));
    await future;
    expect(controller.awaitingReply, isFalse);
    expect(controller.active?.messages, hasLength(3));
  });

  test('sendAudio shows the transcript before requesting a reply', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.voice);
    service.pendingAudio = Completer<AiUserTurn>();
    service.pendingReply = Completer<AiAssistantTurn>();

    final future = controller.sendAudio([1, 2, 3]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.transcribing, isTrue);
    expect(controller.active?.messages, hasLength(1));

    service.pendingAudio!.complete(service._completeAudio());
    await Future<void>.delayed(Duration.zero);
    expect(controller.transcribing, isFalse);
    expect(controller.awaitingReply, isTrue);
    expect(controller.active?.messages.last.text, 'I walked to the market');
    expect(
      controller.active?.messages.where((m) => m.role == 'assistant'),
      hasLength(1),
    );

    service.pendingReply!.complete(service._completeReply('voice'));
    await future;
    expect(controller.awaitingReply, isFalse);
    expect(controller.active?.messages, hasLength(3));
    expect(service.replyCalls, 1);
  });

  test('sendAudio skips empty clips without transcribing', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.voice);

    final outcome = await controller.sendAudio(const []);
    expect(outcome, SendAudioOutcome.empty);
    expect(service.audioCalls, 0);
    expect(controller.transcribing, isFalse);
    expect(controller.errorMessage, isNull);
  });

  test('startConversation stores the selected CEFR level', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    controller.setSelectedCefr('A1');
    await controller.startConversation(ChatReplyModality.text);

    expect(service.lastCefrLevel, 'A1');
    expect(controller.active?.cefrLevel, 'A1');
    expect(controller.selectedCefr, 'A1');
  });

  test('user-first start creates an empty thread', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(
      ChatReplyModality.text,
      opener: ChatOpener.userFirst,
    );

    expect(service.lastOpener, 'user');
    expect(controller.active?.messages, isEmpty);
    expect(controller.showComposer, isTrue);
  });

  test('sendText without an active thread starts a user-first conversation',
      () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.sendText('Hi');

    expect(service.lastOpener, 'user');
    expect(service.createCalls, 1);
    expect(service.textCalls, 1);
    expect(controller.active?.messages, hasLength(2));
    expect(controller.active?.messages.first.role, 'user');
  });

  test('setLanguage with the same code keeps the previous thread', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.text);

    await controller.setLanguage('en');
    expect(controller.active?.messages.first.text, 'Hello there');
    expect(controller.conversations, isNotEmpty);
  });

  test('clearSession drops the previous user thread so the next account reloads',
      () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.text);
    expect(controller.active, isNotNull);

    service.summaries.clear();
    service.summaries.add(
      AiConversationSummary(
        id: 99,
        languageCode: 'en',
        cefrLevel: 'A1',
        title: 'Next user only',
        updatedAt: DateTime.utc(2026, 1, 2),
        preview: 'Next user only',
      ),
    );

    controller.clearSession();
    expect(controller.active, isNull);
    expect(controller.conversations, isEmpty);

    await controller.setLanguage('en');
    expect(controller.active, isNull);
    expect(controller.conversations, hasLength(1));
    expect(controller.conversations.first.id, 99);
  });

  test('in-flight list results are ignored after clearSession', () async {
    final service = _FakeChatService();
    final pending = Completer<List<AiConversationSummary>>();
    service.pendingList = pending;
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    final load = controller.setLanguage('en');
    await Future<void>.delayed(Duration.zero);
    controller.clearSession();
    pending.complete([
      AiConversationSummary(
        id: 1,
        languageCode: 'en',
        cefrLevel: 'B1',
        title: 'Stale user thread',
        updatedAt: DateTime.utc(2026, 1, 1),
        preview: 'Stale user thread',
      ),
    ]);
    await load;

    expect(controller.conversations, isEmpty);
    expect(controller.active, isNull);
  });
}
