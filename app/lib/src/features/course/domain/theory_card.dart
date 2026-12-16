import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

String _str(Object? value) => value is String ? value.trim() : '';

String? _urlOrNull(Object? value) {
  final text = _str(value);
  return text.isEmpty ? null : text;
}

List<Map<String, dynamic>> _maps(Object? raw) => [
      if (raw is List)
        for (final item in raw)
          if (item is Map) Map<String, dynamic>.from(item),
    ];

class TheoryTable {
  const TheoryTable({this.header = const [], this.rows = const []});

  final List<String> header;
  final List<List<String>> rows;

  /// Null when [raw] is not a table.
  static TheoryTable? fromJson(Object? raw) {
    if (raw is! Map) return null;
    List<String> cells(Object? row) => [if (row is List) for (final cell in row) '${cell ?? ''}'.trim()];
    final rowsRaw = raw['rows'];
    final rows = [if (rowsRaw is List) for (final row in rowsRaw) cells(row)];
    final header = cells(raw['header']);
    if (header.isEmpty && rows.isEmpty) return null;
    return TheoryTable(header: header, rows: rows);
  }
}

class TheoryExample {
  const TheoryExample({required this.text, this.translation = ''});

  final String text;
  final String translation;

  factory TheoryExample.fromJson(Map<String, dynamic> json) => TheoryExample(
        text: _str(json['text']),
        translation: _str(json['translation']),
      );
}

class TheoryContent {
  const TheoryContent({
    this.title = '',
    this.rule = '',
    this.table,
    this.examples = const [],
    this.audio = false,
    this.words = const [],
    this.visual = '',
  });

  final String title;
  final String rule;
  final TheoryTable? table;
  final List<TheoryExample> examples;

  /// Ignored for now: there is no theory audio yet.
  final bool audio;
  final List<String> words;
  final String visual;

  factory TheoryContent.fromJson(Object? raw) {
    if (raw is! Map) return const TheoryContent();
    final json = Map<String, dynamic>.from(raw);
    final words = json['words'];
    return TheoryContent(
      title: _str(json['title']),
      rule: _str(json['rule']),
      table: TheoryTable.fromJson(json['table']),
      examples: [for (final item in _maps(json['examples'])) TheoryExample.fromJson(item)],
      audio: json['audio'] == true,
      words: [if (words is List) for (final word in words) '$word'.trim()],
      visual: _str(json['visual']),
    );
  }
}

enum TheoryQuestionKind { theory, practice }

class TheoryQuestion {
  const TheoryQuestion({
    required this.id,
    required this.type,
    required this.kind,
    required this.prompt,
    required this.explain,
    required this.payload,
  });

  final int id;
  final QuestionType type;
  final TheoryQuestionKind kind;
  final String prompt;
  final String explain;
  final QuestionPayload payload;

  /// Null for a question of a type this app does not know or with a payload that cannot be
  /// played: the card then shows without its question.
  static TheoryQuestion? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final type = questionTypeFromName(json['type']);
    if (type == null) return null;
    try {
      return _build(json, type);
    } catch (_) {
      return null;
    }
  }

  static TheoryQuestion? _build(Map<String, dynamic> json, QuestionType type) {
    final payload = QuestionPayload.parse(type, json['payload']);
    if (payload == null) return null;
    return TheoryQuestion(
      id: _int(json['id']),
      type: type,
      kind: _str(json['kind']).toLowerCase() == 'practice' ? TheoryQuestionKind.practice : TheoryQuestionKind.theory,
      prompt: _str(json['prompt']),
      explain: _str(json['explain']),
      payload: payload,
    );
  }
}

/// Which side of the card shows first.
enum TheoryFace { rule, question }

class TheoryCard {
  const TheoryCard({
    required this.id,
    this.name = '',
    this.topic = '',
    this.category = '',
    this.cefr = '',
    this.step = 0,
    this.imageUrl,
    this.content = const TheoryContent(),
    this.question,
    this.faceFirst = TheoryFace.rule,
    this.leitnerBin = 0,
    this.graduated = false,
  });

  final int id;
  final String name;
  final String topic;
  final String category;
  final String cefr;
  final int step;
  final String? imageUrl;
  final TheoryContent content;
  final TheoryQuestion? question;
  final TheoryFace faceFirst;
  final int leitnerBin;
  final bool graduated;

  /// This card asked by its question first, as a review or a lesson asks every card in the deck.
  TheoryCard questionFirst() => TheoryCard(
        id: id,
        name: name,
        topic: topic,
        category: category,
        cefr: cefr,
        step: step,
        imageUrl: imageUrl,
        content: content,
        question: question,
        faceFirst: TheoryFace.question,
        leitnerBin: leitnerBin,
        graduated: graduated,
      );

  factory TheoryCard.fromJson(Map<String, dynamic> json) => TheoryCard(
        id: _int(json['id']),
        name: _str(json['name']),
        topic: _str(json['topic']),
        category: _str(json['category']),
        cefr: _str(json['cefr']),
        step: _int(json['step']),
        imageUrl: _urlOrNull(json['image_url']),
        content: TheoryContent.fromJson(json['content']),
        question: TheoryQuestion.fromJson(json['question']),
        faceFirst: _str(json['face_first']) == 'question' ? TheoryFace.question : TheoryFace.rule,
        leitnerBin: _int(json['leitner_bin']),
        graduated: json['graduated'] == true,
      );
}

/// One square of the course board.
class CourseStep {
  const CourseStep({
    required this.id,
    this.name = '',
    this.topic = '',
    this.category = '',
    this.cefr = '',
    this.step = 0,
    this.title = '',
    this.imageUrl,
    this.hasCard = false,
    this.inDeck = false,
    this.leitnerBin = 0,
    this.graduated = false,
    this.due = false,
  });

  final int id;
  final String name;
  final String topic;
  final String category;
  final String cefr;
  final int step;
  final String title;
  final String? imageUrl;

  /// False while the card is not generated yet: the square shows "coming soon".
  final bool hasCard;
  final bool inDeck;
  final int leitnerBin;
  final bool graduated;
  final bool due;

  factory CourseStep.fromJson(Map<String, dynamic> json) => CourseStep(
        id: _int(json['id']),
        name: _str(json['name']),
        topic: _str(json['topic']),
        category: _str(json['category']),
        cefr: _str(json['cefr']),
        step: _int(json['step']),
        title: _str(json['title']),
        imageUrl: _urlOrNull(json['image_url']),
        hasCard: json['has_card'] == true,
        inDeck: json['in_deck'] == true,
        leitnerBin: _int(json['leitner_bin']),
        graduated: json['graduated'] == true,
        due: json['due'] == true,
      );
}

class CourseBoard {
  const CourseBoard({
    required this.nativeLanguage,
    required this.learningLanguage,
    this.hasGeneration = false,
    this.steps = const [],
  });

  final String nativeLanguage;
  final String learningLanguage;

  /// Whether the server is generating (or has generated) cards for this pair.
  final bool hasGeneration;
  final List<CourseStep> steps;

  factory CourseBoard.fromJson(Map<String, dynamic> json) => CourseBoard(
        nativeLanguage: _str(json['native_language']),
        learningLanguage: _str(json['learning_language']),
        hasGeneration: json['generation'] != null,
        steps: [for (final item in _maps(json['steps'])) CourseStep.fromJson(item)],
      );
}
