import 'package:archipelago/src/features/course/domain/theory_card.dart';

/// A mcq question; choice `b` (`lo`) is right.
Map<String, dynamic> mcqQuestionJson() => {
      'id': 31,
      'type': 'mcq',
      'kind': 'theory',
      'prompt': 'Which article goes before zaino?',
      'explain': 'zaino starts with z, which takes lo.',
      'payload': {
        'choices': [
          {'id': 'a', 'text': 'il'},
          {'id': 'b', 'text': 'lo'},
          {'id': 'c', 'text': 'la'},
        ],
        'correct_id': 'b',
      },
    };

Map<String, dynamic> closeQuestionJson() => {
      'id': 32,
      'type': 'close',
      'kind': 'practice',
      'prompt': 'Fill in "the" (masculine).',
      'explain': 's + consonant takes lo.',
      'payload': {'sentence': '___ studente legge.', 'correct': 'Lo'},
    };

Map<String, dynamic> ruleFirstJson({
  int id = 11,
  String title = 'lo before z',
  bool question = true,
  String? imageUrl,
  String? key,
  String name = 'lo-before-z',
  String? category,
  Map<String, dynamic>? table,
  List<Map<String, dynamic>> examples = const [
    {'text': 'Lo zaino è pesante.', 'translation': 'The backpack is heavy.'},
  ],
}) =>
    {
      'id': id,
      'name': name,
      if (category != null) 'category': category,
      'cefr': 'A1',
      'image_url': imageUrl,
      'content': {
        if (key != null) 'key': key,
        'title': title,
        'rule': 'Use `lo`, not `il`, before s + consonant or z.',
        'table': table,
        'examples': examples,
        'audio': true,
      },
      'question': question ? mcqQuestionJson() : null,
      'face_first': 'rule',
    };

Map<String, dynamic> questionFirstJson({int id = 12, bool question = true, Map<String, dynamic>? questionJson}) => {
      'id': id,
      'name': 'il-lo-l',
      'cefr': 'A1',
      'content': {
        'title': 'il, lo or l before a noun',
        'rule': 'Masculine "the" is il, but lo before z.',
        'table': {
          'header': ['Article', 'Before'],
          'rows': [
            ['il', 'consonant'],
            ['lo', 's+cons., z'],
          ],
        },
        'examples': <Object>[],
      },
      'question': question ? (questionJson ?? mcqQuestionJson()) : null,
      'face_first': 'question',
      'leitner_bin': 2,
    };

TheoryCard ruleFirstCard({int id = 11, String title = 'lo before z', bool question = true}) =>
    TheoryCard.fromJson(ruleFirstJson(id: id, title: title, question: question));

TheoryCard questionFirstCard({int id = 12, bool question = true}) =>
    TheoryCard.fromJson(questionFirstJson(id: id, question: question));
