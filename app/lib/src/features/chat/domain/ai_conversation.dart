class AiMessage {
  final int id;
  final String role;
  final String text;
  final String modality;
  final int seq;
  final DateTime createdAt;
  final bool hasAudio;
  final String? audioBase64;
  final String? audioMime;

  const AiMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.modality,
    required this.seq,
    required this.createdAt,
    required this.hasAudio,
    this.audioBase64,
    this.audioMime,
  });

  bool get isUser => role == 'user';

  factory AiMessage.fromJson(Map<String, dynamic> json) {
    return AiMessage(
      id: json['id'] as int,
      role: json['role'] as String,
      text: json['text'] as String,
      modality: json['modality'] as String? ?? 'text',
      seq: json['seq'] as int,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      hasAudio: json['has_audio'] as bool? ?? false,
      audioBase64: json['audio_base64'] as String?,
      audioMime: json['audio_mime'] as String?,
    );
  }

  AiMessage copyWith({
    bool? hasAudio,
    String? audioBase64,
    String? audioMime,
  }) {
    return AiMessage(
      id: id,
      role: role,
      text: text,
      modality: modality,
      seq: seq,
      createdAt: createdAt,
      hasAudio: hasAudio ?? this.hasAudio,
      audioBase64: audioBase64 ?? this.audioBase64,
      audioMime: audioMime ?? this.audioMime,
    );
  }
}

class AiConversationSummary {
  final int id;
  final String languageCode;
  final String cefrLevel;
  final String? title;
  final DateTime updatedAt;
  final String? preview;

  const AiConversationSummary({
    required this.id,
    required this.languageCode,
    required this.cefrLevel,
    required this.updatedAt,
    this.title,
    this.preview,
  });

  factory AiConversationSummary.fromJson(Map<String, dynamic> json) {
    return AiConversationSummary(
      id: json['id'] as int,
      languageCode: json['language_code'] as String,
      cefrLevel: json['cefr_level'] as String? ?? 'B1',
      title: json['title'] as String?,
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      preview: json['preview'] as String?,
    );
  }
}

class AiConversationDetail {
  final int id;
  final String languageCode;
  final String cefrLevel;
  final String? title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<AiMessage> messages;

  const AiConversationDetail({
    required this.id,
    required this.languageCode,
    required this.cefrLevel,
    required this.createdAt,
    required this.updatedAt,
    required this.messages,
    this.title,
  });

  factory AiConversationDetail.fromJson(Map<String, dynamic> json) {
    final raw = json['messages'];
    return AiConversationDetail(
      id: json['id'] as int,
      languageCode: json['language_code'] as String,
      cefrLevel: json['cefr_level'] as String? ?? 'B1',
      title: json['title'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      messages: raw is List
          ? raw
              .whereType<Map<String, dynamic>>()
              .map(AiMessage.fromJson)
              .toList()
          : const [],
    );
  }

  AiConversationDetail copyWith({
    List<AiMessage>? messages,
    String? title,
    DateTime? updatedAt,
  }) {
    return AiConversationDetail(
      id: id,
      languageCode: languageCode,
      cefrLevel: cefrLevel,
      title: title ?? this.title,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
    );
  }

  AiConversationDetail withAppended(AiMessage message) {
    return copyWith(messages: [...messages, message]);
  }
}

class AiMessageTurn {
  final AiConversationDetail conversation;
  final AiMessage userMessage;
  final AiMessage assistantMessage;

  const AiMessageTurn({
    required this.conversation,
    required this.userMessage,
    required this.assistantMessage,
  });

  factory AiMessageTurn.fromJson(Map<String, dynamic> json) {
    return AiMessageTurn(
      conversation: AiConversationDetail.fromJson(
        json['conversation'] as Map<String, dynamic>,
      ),
      userMessage:
          AiMessage.fromJson(json['user_message'] as Map<String, dynamic>),
      assistantMessage:
          AiMessage.fromJson(json['assistant_message'] as Map<String, dynamic>),
    );
  }
}

class AiUserTurn {
  final AiConversationDetail conversation;
  final AiMessage userMessage;

  const AiUserTurn({
    required this.conversation,
    required this.userMessage,
  });

  factory AiUserTurn.fromJson(Map<String, dynamic> json) {
    return AiUserTurn(
      conversation: AiConversationDetail.fromJson(
        json['conversation'] as Map<String, dynamic>,
      ),
      userMessage:
          AiMessage.fromJson(json['user_message'] as Map<String, dynamic>),
    );
  }
}

class AiAssistantTurn {
  final AiConversationDetail conversation;
  final AiMessage assistantMessage;

  const AiAssistantTurn({
    required this.conversation,
    required this.assistantMessage,
  });

  factory AiAssistantTurn.fromJson(Map<String, dynamic> json) {
    return AiAssistantTurn(
      conversation: AiConversationDetail.fromJson(
        json['conversation'] as Map<String, dynamic>,
      ),
      assistantMessage: AiMessage.fromJson(
        json['assistant_message'] as Map<String, dynamic>,
      ),
    );
  }
}

class ChatAudioTurnEvent {
  final String type;
  final String? text;
  final AiMessage? userMessage;
  final AiMessage? assistantMessage;
  final AiConversationDetail? conversation;
  final List<int>? audioBytes;
  final String audioMime;
  final String? errorMessage;

  const ChatAudioTurnEvent({
    required this.type,
    this.text,
    this.userMessage,
    this.assistantMessage,
    this.conversation,
    this.audioBytes,
    this.audioMime = 'audio/mpeg',
    this.errorMessage,
  });
}
