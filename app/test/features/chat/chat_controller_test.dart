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
  int audioTurnCalls = 0;
  String? lastCefrLevel;
  String? lastOpener;
  String? lastTopic;
  String? lastContext;
  Completer<AiMessageTurn>? pendingText;
  Completer<AiUserTurn>? pendingAudio;
  Completer<AiAssistantTurn>? pendingReply;
  Stream<ChatAudioTurnEvent>? audioTurnEvents;
  final List<Completer<AiConversationDetail>> pendingCreates = [];
  Completer<AiConversationDetail>? pendingGet;
  int nextCreateId = 1;

  @override
  Future<List<AiConversationSummary>> listConversations(
      String languageCode) async {
    return summaries;
  }

  @override
  Future<AiConversationDetail> createConversation({
    required String languageCode,
    required String modality,
    required String cefrLevel,
    required String opener,
    String? topic,
    String? context,
  }) async {
    createCalls += 1;
    lastCefrLevel = cefrLevel;
    lastOpener = opener;
    lastTopic = topic;
    lastContext = context;
    if (pendingCreates.isNotEmpty) {
      return pendingCreates.removeAt(0).future;
    }
    return _finishCreate(
      languageCode: languageCode,
      modality: modality,
      cefrLevel: cefrLevel,
      opener: opener,
      topic: topic,
    );
  }

  AiConversationDetail _finishCreate({
    required String languageCode,
    required String modality,
    required String cefrLevel,
    required String opener,
    String? topic,
    int? id,
  }) {
    final agentOpens = opener != 'user';
    final createdId = id ?? nextCreateId++;
    detail = AiConversationDetail(
      id: createdId,
      languageCode: languageCode,
      cefrLevel: cefrLevel,
      title: topic ?? (agentOpens ? 'Hello there' : null),
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      messages: [
        if (agentOpens)
          _msg(
              id: createdId * 10,
              role: 'assistant',
              text: topic ?? 'Hello there',
              modality: modality,
              seq: 1),
      ],
    );
    summaries.add(
      AiConversationSummary(
        id: createdId,
        languageCode: languageCode,
        cefrLevel: cefrLevel,
        title: detail!.title ?? 'Hello there',
        updatedAt: DateTime.utc(2026, 1, 1),
        preview: detail!.title ?? 'Hello there',
      ),
    );
    return detail!;
  }

  @override
  Future<AiConversationDetail> getConversation(int id) async {
    if (pendingGet != null) {
      return pendingGet!.future;
    }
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
  Stream<ChatAudioTurnEvent> sendAudioTurn({
    required int conversationId,
    required List<int> bytes,
    required String filename,
  }) async* {
    audioTurnCalls += 1;
    if (audioTurnEvents != null) {
      yield* audioTurnEvents!;
      return;
    }
    final user = _msg(
      id: 21,
      role: 'user',
      text: 'I walked to the market',
      modality: 'voice',
      seq: 2,
    );
    final assistant = _msg(
      id: 22,
      role: 'assistant',
      text: 'What did you buy?',
      modality: 'voice',
      seq: 3,
    );
    yield ChatAudioTurnEvent(
        type: 'transcript', userMessage: user, text: user.text);
    yield ChatAudioTurnEvent(
      type: 'audio_chunk',
      audioBytes: const [1, 2, 3],
    );
    detail = detail!.copyWith(messages: [...detail!.messages, user, assistant]);
    yield ChatAudioTurnEvent(
      type: 'done',
      userMessage: user,
      assistantMessage: assistant,
      conversation: detail,
    );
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

  test('sendAudio shows the transcript before the assistant reply', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.voice);

    final user = _msg(
      id: 21,
      role: 'user',
      text: 'I walked to the market',
      modality: 'voice',
      seq: 2,
    );
    final assistant = _msg(
      id: 22,
      role: 'assistant',
      text: 'What did you buy?',
      modality: 'voice',
      seq: 3,
    );
    final gate = Completer<void>();
    service.audioTurnEvents = () async* {
      yield ChatAudioTurnEvent(
        type: 'transcript',
        userMessage: user,
        text: user.text,
      );
      await gate.future;
      yield ChatAudioTurnEvent(
        type: 'done',
        userMessage: user,
        assistantMessage: assistant,
      );
    }();

    final future = controller.sendAudio([1, 2, 3]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.transcribing, isFalse);
    expect(controller.awaitingReply, isTrue);
    expect(controller.active?.messages.last.text, 'I walked to the market');
    expect(
      controller.active?.messages.where((m) => m.role == 'assistant'),
      hasLength(1),
    );

    gate.complete();
    await future;
    expect(controller.awaitingReply, isFalse);
    expect(controller.active?.messages, hasLength(3));
    expect(service.audioTurnCalls, 1);
  });

  test('sendAudio skips empty clips without transcribing', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.voice);

    final outcome = await controller.sendAudio(const []);
    expect(outcome, SendAudioOutcome.empty);
    expect(service.audioTurnCalls, 0);
    expect(controller.transcribing, isFalse);
    expect(controller.errorMessage, isNull);
  });

  test('startConversation stores the selected CEFR level', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(
      ChatReplyModality.text,
      cefrLevel: 'A1',
    );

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
    controller.setSelectedCefr('C1');
    await controller.sendText('Hi');

    expect(service.lastOpener, 'user');
    expect(service.lastCefrLevel, 'C1');
    expect(service.createCalls, 1);
    expect(service.textCalls, 1);
    expect(controller.active?.messages, hasLength(2));
    expect(controller.active?.messages.first.role, 'user');
  });

  test('startConversation forwards topic and context', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(
      ChatReplyModality.voice,
      opener: ChatOpener.agentTopic,
      topic: 'Order at a café',
      context: 'Role-play ordering at a café.',
    );

    expect(service.lastOpener, 'agent');
    expect(service.lastTopic, 'Order at a café');
    expect(service.lastContext, 'Role-play ordering at a café.');
    expect(controller.replyModality, ChatReplyModality.voice);
  });

  test('closeActive during sendText does not resurrect the dismissed thread',
      () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.text);
    service.pendingText = Completer<AiMessageTurn>();

    final future = controller.sendText('Hi');
    await Future<void>.delayed(Duration.zero);
    expect(controller.awaitingReply, isTrue);

    controller.closeActive();
    expect(controller.active, isNull);
    expect(controller.awaitingReply, isFalse);
    expect(controller.sending, isFalse);

    service.pendingText!.complete(service._completeText('Hi', 'text'));
    await future;

    expect(controller.active, isNull);
    expect(controller.awaitingReply, isFalse);
  });

  test('late create after dismiss does not replace a newer thread', () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    final firstCreate = Completer<AiConversationDetail>();
    final secondCreate = Completer<AiConversationDetail>();
    service.pendingCreates.addAll([firstCreate, secondCreate]);

    final first = controller.startConversation(
      ChatReplyModality.text,
      opener: ChatOpener.agentTopic,
      topic: 'Order at a café',
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.starting, isTrue);

    controller.closeActive();
    expect(controller.active, isNull);
    expect(controller.starting, isFalse);

    final second = controller.startConversation(
      ChatReplyModality.text,
      opener: ChatOpener.agentTopic,
      topic: 'Introduce yourself',
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.starting, isTrue);

    secondCreate.complete(
      service._finishCreate(
        languageCode: 'en',
        modality: 'text',
        cefrLevel: 'B1',
        opener: 'agent',
        topic: 'Introduce yourself',
        id: 20,
      ),
    );
    await second;
    expect(controller.active?.id, 20);
    expect(controller.active?.title, 'Introduce yourself');

    firstCreate.complete(
      service._finishCreate(
        languageCode: 'en',
        modality: 'text',
        cefrLevel: 'B1',
        opener: 'agent',
        topic: 'Order at a café',
        id: 10,
      ),
    );
    await first;

    expect(controller.active?.id, 20);
    expect(controller.active?.title, 'Introduce yourself');
    expect(controller.starting, isFalse);
  });

  test('closeActive during openConversation does not reopen the thread',
      () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.text);
    controller.closeActive();

    service.pendingGet = Completer<AiConversationDetail>();
    final future = controller.openConversation(1);
    await Future<void>.delayed(Duration.zero);
    expect(controller.loadingConversation, isTrue);
    expect(controller.sending, isTrue);

    controller.closeActive();
    expect(controller.active, isNull);
    expect(controller.loadingConversation, isFalse);
    expect(controller.sending, isFalse);

    service.pendingGet!.complete(service.detail!);
    await future;

    expect(controller.active, isNull);
    expect(controller.loadingConversation, isFalse);
    expect(controller.sending, isFalse);
  });

  test('dismissed sendAudio finally does not clear a newer thread wait state',
      () async {
    final service = _FakeChatService();
    final controller = ChatController(service: service);
    addTearDown(controller.dispose);

    await controller.setLanguage('en');
    await controller.startConversation(ChatReplyModality.voice);

    final firstUser = _msg(
      id: 21,
      role: 'user',
      text: 'First clip',
      modality: 'voice',
      seq: 2,
    );
    final firstGate = Completer<void>();
    service.audioTurnEvents = () async* {
      yield ChatAudioTurnEvent(
        type: 'transcript',
        userMessage: firstUser,
        text: firstUser.text,
      );
      await firstGate.future;
    }();

    final first = controller.sendAudio([1, 2, 3]);
    await Future<void>.delayed(Duration.zero);
    expect(controller.awaitingReply, isTrue);

    controller.closeActive();
    expect(controller.active, isNull);

    await controller.startConversation(ChatReplyModality.text);
    service.pendingText = Completer<AiMessageTurn>();
    final second = controller.sendText('Hi');
    await Future<void>.delayed(Duration.zero);
    expect(controller.awaitingReply, isTrue);
    expect(controller.active, isNotNull);

    firstGate.complete();
    await first;

    expect(controller.awaitingReply, isTrue);
    expect(controller.active, isNotNull);

    service.pendingText!.complete(service._completeText('Hi', 'text'));
    await second;
    expect(controller.awaitingReply, isFalse);
  });
}
