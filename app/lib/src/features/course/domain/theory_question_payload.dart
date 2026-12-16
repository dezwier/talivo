/// The bodies of a question (mcq, close, match, order), shared by the theory cards and the old
/// quiz items: both carry the same keys.
enum QuestionType { mcq, match, order, close }

/// The type named by the API; null for a type this app does not know.
QuestionType? questionTypeFromName(Object? value) {
  return switch ('$value'.trim().toLowerCase()) {
    'mcq' => QuestionType.mcq,
    'match' => QuestionType.match,
    'order' => QuestionType.order,
    'close' => QuestionType.close,
    _ => null,
  };
}

class QuestionChoice {
  const QuestionChoice({required this.id, required this.text});

  final String id;
  final String text;

  factory QuestionChoice.fromJson(Map<String, dynamic> json) {
    return QuestionChoice(
      id: readQuestionString(json['id']),
      text: readQuestionString(json['text']),
    );
  }
}

class QuestionPair {
  const QuestionPair({required this.left, required this.right});

  final String left;
  final String right;

  factory QuestionPair.fromJson(Map<String, dynamic> json) {
    return QuestionPair(
      left: readQuestionString(json['left']),
      right: readQuestionString(json['right']),
    );
  }
}

sealed class QuestionPayload {
  const QuestionPayload();

  /// The payload of a [type] question, or null when it is too incomplete to play.
  static QuestionPayload? parse(QuestionType type, Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final payload = switch (type) {
      QuestionType.mcq => McqPayload.fromJson(json),
      QuestionType.close => ClosePayload.fromJson(json),
      QuestionType.match => MatchPayload.fromJson(json),
      QuestionType.order => OrderPayload.fromJson(json),
    };
    return payload.isPlayable ? payload : null;
  }

  bool get isPlayable;
}

class McqPayload extends QuestionPayload {
  const McqPayload({this.choices = const [], this.correctId = ''});

  final List<QuestionChoice> choices;
  final String correctId;

  factory McqPayload.fromJson(Map<String, dynamic> json) {
    return McqPayload(
      choices: readQuestionChoices(json['choices']),
      correctId: readQuestionString(json['correct_id']),
    );
  }

  @override
  bool get isPlayable => choices.length >= 2 && correctId.isNotEmpty && choices.any((c) => c.id == correctId);
}

class ClosePayload extends QuestionPayload {
  const ClosePayload({this.sentence = '', this.correct = ''});

  final String sentence;
  final String correct;

  factory ClosePayload.fromJson(Map<String, dynamic> json) {
    return ClosePayload(
      sentence: readQuestionString(json['sentence']),
      correct: readQuestionString(json['correct']),
    );
  }

  @override
  bool get isPlayable => sentence.isNotEmpty && correct.isNotEmpty;
}

class MatchPayload extends QuestionPayload {
  const MatchPayload({this.pairs = const []});

  final List<QuestionPair> pairs;

  factory MatchPayload.fromJson(Map<String, dynamic> json) {
    return MatchPayload(pairs: readQuestionPairs(json['pairs']));
  }

  @override
  bool get isPlayable => pairs.length >= 2;
}

class OrderPayload extends QuestionPayload {
  const OrderPayload({this.tokens = const [], this.correct = const []});

  final List<String> tokens;
  final List<String> correct;

  factory OrderPayload.fromJson(Map<String, dynamic> json) {
    return OrderPayload(
      tokens: readQuestionTokens(json['tokens']),
      correct: readCorrectTokens(json['correct']),
    );
  }

  @override
  bool get isPlayable => tokens.length >= 2 && correct.length == tokens.length;
}

List<QuestionChoice> readQuestionChoices(Object? raw) => [
      if (raw is List)
        for (final item in raw)
          if (item is Map) QuestionChoice.fromJson(Map<String, dynamic>.from(item)),
    ];

List<QuestionPair> readQuestionPairs(Object? raw) => [
      if (raw is List)
        for (final item in raw)
          if (item is Map) QuestionPair.fromJson(Map<String, dynamic>.from(item)),
    ];

List<String> readQuestionTokens(Object? raw) => [
      if (raw is List) for (final item in raw) readQuestionString(item),
    ];

/// `correct` as the right order of tokens; empty when it is not a list.
List<String> readCorrectTokens(Object? raw) => raw is List ? [for (final item in raw) readQuestionString(item)] : const <String>[];

/// A string, number or bool as trimmed text; anything else (null, a map, a list) as empty.
String readQuestionString(Object? value) => value is String || value is num || value is bool ? '$value'.trim() : '';
