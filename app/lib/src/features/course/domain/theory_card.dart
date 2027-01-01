import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/held_back.dart';

int _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('$value') ?? 0;
}

String _str(Object? value) => value is String ? value.trim() : '';

/// Null for a missing or blank string.
String? _strOrNull(Object? value) {
  final text = _str(value);
  return text.isEmpty ? null : text;
}

/// The API's `category`, else the first part of the card's dotted name (`phonology.vowels.x`).
String _categoryOf(Map<String, dynamic> json) {
  final category = _str(json['category']);
  if (category.isNotEmpty) return category;
  final name = _str(json['name']);
  return name.contains('.') ? name.split('.').first : '';
}

/// Texts in the learned language -> how each is read in Latin letters; empty when [raw] is no map.
Map<String, String> _readings(Object? raw) => {
      if (raw is Map)
        for (final entry in raw.entries)
          if (entry.key is String && entry.value is String && (entry.value as String).trim().isNotEmpty)
            (entry.key as String).trim(): (entry.value as String).trim(),
    };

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
    this.key,
    this.title = '',
    this.rule = '',
    this.table,
    this.examples = const [],
    this.audio = false,
    this.words = const [],
    this.readings = const {},
  });

  /// The texts of the card's faces in the learned language (as shown, without backticks) -> how
  /// each is read in Latin letters; empty for a language in the learner's own script.
  final Map<String, String> readings;

  /// The card's form(s) at a glance (`č = ch`, `esu · esi · yra`); null on old cards, which then
  /// show their title in its place.
  final String? key;
  final String title;
  final String rule;
  final TheoryTable? table;
  final List<TheoryExample> examples;

  /// The card is about sounds. The back's speakers do not depend on it: every card whose learning
  /// language has TTS has them (`TheoryFlipCard.learningLanguage`).
  final bool audio;
  final List<String> words;

  factory TheoryContent.fromJson(Object? raw) {
    if (raw is! Map) return const TheoryContent();
    final json = Map<String, dynamic>.from(raw);
    final words = json['words'];
    return TheoryContent(
      key: _strOrNull(json['key']),
      title: _str(json['title']),
      rule: _str(json['rule']),
      table: TheoryTable.fromJson(json['table']),
      examples: [for (final item in _maps(json['examples'])) TheoryExample.fromJson(item)],
      audio: json['audio'] == true,
      words: [if (words is List) for (final word in words) '$word'.trim()],
      readings: _readings(json['readings']),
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
    this.readings = const {},
  });

  /// The question's texts in the learned language -> how each is read in Latin letters.
  final Map<String, String> readings;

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
      readings: _readings(json['readings']),
    );
  }
}

class TheoryCard {
  const TheoryCard({
    required this.id,
    this.name = '',
    this.topic = '',
    this.category = '',
    this.cefr = '',
    this.step = 0,
    this.content = const TheoryContent(),
    this.question,
    this.leitnerBin = 0,
    this.graduated = false,
  });

  final int id;
  final String name;
  final String topic;
  final String category;
  final String cefr;
  final int step;
  final TheoryContent content;
  final TheoryQuestion? question;
  final int leitnerBin;
  final bool graduated;

  factory TheoryCard.fromJson(Map<String, dynamic> json) => TheoryCard(
        id: _int(json['id']),
        name: _str(json['name']),
        topic: _str(json['topic']),
        category: _categoryOf(json),
        cefr: _str(json['cefr']),
        step: _int(json['step']),
        content: TheoryContent.fromJson(json['content']),
        question: TheoryQuestion.fromJson(json['question']),
        leitnerBin: _int(json['leitner_bin']),
        graduated: json['graduated'] == true,
      );
}

/// One card (step) of the course board, as `GET /course` lists it.
class CourseStep {
  const CourseStep({
    required this.id,
    this.name = '',
    this.topic = '',
    this.category = '',
    this.cefr = '',
    this.step = 0,
    this.title = '',
    this.hasCard = false,
    this.inDeck = false,
    this.leitnerBin = 0,
    this.graduated = false,
    this.due = false,
    this.locked = false,
    this.repetition,
  });

  final int id;
  final String name;
  final String topic;
  final String category;
  final String cefr;
  final int step;
  final String title;

  /// False while the card is not generated yet: "coming soon".
  final bool hasCard;
  final bool inDeck;
  final int leitnerBin;
  final bool graduated;
  final bool due;

  /// A card not in the deck yet of a level the learner needs Premium for.
  final bool locked;

  /// How much reviewing the rule needs: `once` or `drill`; null where the board does not say.
  final String? repetition;

  /// The step of a [card] in hand (a lesson's), as learned as the card says.
  factory CourseStep.ofCard(TheoryCard card) => CourseStep(
        id: card.id,
        name: card.name,
        topic: card.topic,
        category: card.category,
        cefr: card.cefr,
        step: card.step,
        title: card.content.title.isNotEmpty ? card.content.title : card.name,
        hasCard: true,
        inDeck: true,
        leitnerBin: card.leitnerBin,
        graduated: card.graduated,
      );

  factory CourseStep.fromJson(Map<String, dynamic> json) => CourseStep(
        id: _int(json['id']),
        name: _str(json['name']),
        topic: _str(json['topic']),
        category: _str(json['category']),
        cefr: _str(json['cefr']),
        step: _int(json['step']),
        title: _str(json['title']),
        hasCard: json['has_card'] == true,
        inDeck: json['in_deck'] == true,
        leitnerBin: _int(json['leitner_bin']),
        graduated: json['graduated'] == true,
        due: json['due'] == true,
        locked: json['locked'] == true,
        repetition: _strOrNull(json['repetition'])?.toLowerCase(),
      );
}

class CourseBoard {
  const CourseBoard({
    required this.nativeLanguage,
    required this.learningLanguage,
    this.hasGeneration = false,
    this.steps = const [],
    this.leitner = const LeitnerSettings(),
    this.heldBack = false,
  });

  /// Kept with [heldBackKey]: New and Review do not start from it.
  final bool heldBack;

  final String nativeLanguage;
  final String learningLanguage;

  /// How the cards move through the Leitner bins (the defaults from an API that does not say).
  final LeitnerSettings leitner;

  /// Whether the server is generating (or has generated) cards for this pair.
  final bool hasGeneration;
  final List<CourseStep> steps;

  factory CourseBoard.fromJson(Map<String, dynamic> json) => CourseBoard(
        nativeLanguage: _str(json['native_language']),
        learningLanguage: _str(json['learning_language']),
        hasGeneration: json['generation'] != null,
        steps: [for (final item in _maps(json['steps'])) CourseStep.fromJson(item)],
        leitner: LeitnerSettings.fromJson(json),
        heldBack: json[heldBackKey] == true,
      );
}
