import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _card({Object? question, Object? table, List<Object>? examples}) => {
      'id': 7,
      'name': 'ser_estar',
      'topic': 'verbs',
      'category': 'grammar',
      'cefr': 'A1',
      'step': 3,
      'image_url': 'https://x/y.png',
      'content': {
        'title': 'Ser vs estar',
        'rule': 'Use ser for identity.',
        'table': table,
        'examples': examples ?? [],
        'audio': true,
        'words': ['ser', 'estar'],
        'visual': 'a scale',
      },
      'question': question,
      'face_first': 'question',
      'leitner_bin': 2,
      'graduated': false,
    };

Map<String, dynamic> _mcq() => {
      'id': 11,
      'type': 'mcq',
      'kind': 'practice',
      'prompt': 'Pick',
      'explain': 'Because',
      'payload': {
        'choices': [
          {'id': 'a', 'text': 'es'},
          {'id': 'b', 'text': 'está'},
        ],
        'correct_id': 'b',
      },
    };

void main() {
  group('TheoryCard.fromJson', () {
    test('full card with table, examples and an mcq question', () {
      final card = TheoryCard.fromJson(_card(
        question: _mcq(),
        table: {
          'header': ['', 'ser'],
          'rows': [
            ['yo', 'soy'],
          ],
        },
        examples: [
          {'text': 'Soy Ana', 'translation': 'I am Ana'},
        ],
      ));
      expect(card.id, 7);
      expect(card.name, 'ser_estar');
      expect(card.cefr, 'A1');
      expect(card.step, 3);
      expect(card.imageUrl, 'https://x/y.png');
      expect(card.content.title, 'Ser vs estar');
      expect(card.content.rule, 'Use ser for identity.');
      expect(card.content.table!.header, ['', 'ser']);
      expect(card.content.table!.rows.single, ['yo', 'soy']);
      expect(card.content.examples.single.text, 'Soy Ana');
      expect(card.content.examples.single.translation, 'I am Ana');
      expect(card.content.audio, isTrue);
      expect(card.content.words, ['ser', 'estar']);
      expect(card.content.visual, 'a scale');
      expect(card.leitnerBin, 2);
      expect(card.graduated, isFalse);
      final q = card.question!;
      expect(q.id, 11);
      expect(q.type, QuestionType.mcq);
      expect(q.kind, TheoryQuestionKind.practice);
      expect(q.prompt, 'Pick');
      expect(q.explain, 'Because');
      expect((q.payload as McqPayload).correctId, 'b');
    });

    test('null table, empty examples, null question, no image', () {
      final json = _card()..['image_url'] = null;
      final card = TheoryCard.fromJson(json);
      expect(card.content.table, isNull);
      expect(card.content.examples, isEmpty);
      expect(card.question, isNull);
      expect(card.imageUrl, isNull);
    });

    test('unknown question type leaves the card intact and the question null', () {
      final q = _mcq()..['type'] = 'telepathy';
      final card = TheoryCard.fromJson(_card(question: q));
      expect(card.question, isNull);
      expect(card.content.rule, 'Use ser for identity.');
    });

    test('malformed payload skips the question only', () {
      final q = _mcq()..['payload'] = {'choices': 'nope'};
      final card = TheoryCard.fromJson(_card(question: q));
      expect(card.question, isNull);
      expect(card.content.title, 'Ser vs estar');
    });

    test('close, match and order questions parse', () {
      TheoryQuestion? parse(String type, Map<String, dynamic> payload) =>
          TheoryCard.fromJson(_card(question: {'id': 1, 'type': type, 'kind': 'theory', 'prompt': 'p', 'explain': '', 'payload': payload})).question;
      expect((parse('close', {'sentence': 'Yo ___ Ana', 'correct': 'soy'})!.payload as ClosePayload).correct, 'soy');
      expect(
        (parse('match', {
          'pairs': [
            {'left': 'a', 'right': 'b'},
            {'left': 'c', 'right': 'd'},
          ],
        })!.payload as MatchPayload)
            .pairs
            .length,
        2,
      );
      final order = parse('order', {
        'tokens': ['b', 'a'],
        'correct': ['a', 'b'],
      })!;
      expect(order.kind, TheoryQuestionKind.theory);
      expect((order.payload as OrderPayload).correct, ['a', 'b']);
    });

    test('the key: the forms at a glance, trimmed; null on old cards without one', () {
      final json = _card();
      (json['content'] as Map<String, dynamic>)['key'] = '  č = ch ';
      expect(TheoryCard.fromJson(json).content.key, 'č = ch');
      expect(TheoryCard.fromJson(_card()).content.key, isNull, reason: 'an old card has no key');
      (json['content'] as Map<String, dynamic>)['key'] = '  ';
      expect(TheoryCard.fromJson(json).content.key, isNull);
      (json['content'] as Map<String, dynamic>)['key'] = 7;
      expect(TheoryCard.fromJson(json).content.key, isNull);
    });

    test('category: as the API gives it, else the first part of the name', () {
      expect(TheoryCard.fromJson(_card()).category, 'grammar');
      final json = _card()
        ..remove('category')
        ..['name'] = 'phonology.consonants.c_caron';
      expect(TheoryCard.fromJson(json).category, 'phonology');
    });

    test('missing fields do not throw', () {
      final card = TheoryCard.fromJson({'id': 1});
      expect(card.content.title, '');
      expect(card.question, isNull);
    });
  });

  group('skipping a bad question', () {
    TheoryQuestion? parse(String type, Object? payload) => TheoryCard.fromJson(_card(
            question: {'id': 1, 'type': type, 'kind': 'theory', 'prompt': 'p', 'explain': '', 'payload': payload}))
        .question;

    test('int ids and int correct_id still play, compared as strings', () {
      final q = parse('mcq', {
        'choices': [
          {'id': 1, 'text': 'es'},
          {'id': 2, 'text': 'está'},
        ],
        'correct_id': 2,
      });
      expect(q, isNotNull);
      expect((q!.payload as McqPayload).correctId, '2');
    });

    test('a map where a string belongs skips the question, not the card', () {
      final card = TheoryCard.fromJson(_card(
        question: _mcq()..['payload'] = {
            'choices': [
              {'id': {'x': 1}, 'text': 'a'},
              {'id': 'b', 'text': 'b'},
            ],
            'correct_id': {'x': 1},
          },
      ));
      expect(card.question, isNull);
      expect(card.content.title, 'Ser vs estar');
      expect(parse('close', {'sentence': {'a': 1}, 'correct': 5}), isNull);
      expect(parse('close', {'sentence': 12, 'correct': 'x'})!.type, QuestionType.close);
    });

    test('order with correct length different from tokens', () {
      expect(parse('order', {'tokens': ['a', 'b', 'c'], 'correct': ['a', 'b']}), isNull);
    });

    test('match with one pair', () {
      expect(parse('match', {'pairs': [{'left': 'a', 'right': 'b'}]}), isNull);
    });

    test('mcq whose correct_id is not among the choices', () {
      expect(
        parse('mcq', {
          'choices': [
            {'id': 'a', 'text': 'x'},
            {'id': 'b', 'text': 'y'},
          ],
          'correct_id': 'z',
        }),
        isNull,
      );
    });
  });

  group('CourseBoard.fromJson', () {
    test('steps and generation', () {
      final board = CourseBoard.fromJson({
        'native_language': 'en',
        'learning_language': 'es',
        'generation': {'x': 1},
        'steps': [
          {
            'id': 1,
            'name': 'ser',
            'topic': 'verbs',
            'category': 'grammar',
            'cefr': 'A1',
            'step': 1,
            'title': 'Ser',
            'image_url': null,
            'has_card': true,
            'in_deck': true,
            'leitner_bin': 3,
            'graduated': false,
            'due': true,
            'practiced': true,
          },
          {'id': 2, 'name': 'estar', 'has_card': false},
        ],
      });
      expect(board.nativeLanguage, 'en');
      expect(board.learningLanguage, 'es');
      expect(board.hasGeneration, isTrue);
      expect(board.steps.length, 2);
      expect(board.steps[0].title, 'Ser');
      expect(board.steps[0].due, isTrue);
      expect(board.steps[0].inDeck, isTrue);
      expect(board.steps[0].leitnerBin, 3);
      expect(board.steps[0].practiced, isTrue);
      expect(board.steps[1].practiced, isFalse, reason: 'an older server sends no practiced: false');
      expect(board.steps[1].hasCard, isFalse);
      expect(board.steps[1].imageUrl, isNull);
      expect(board.steps[1].inDeck, isFalse);
    });

    test('null generation and empty steps', () {
      final board = CourseBoard.fromJson({'native_language': 'en', 'learning_language': 'es', 'generation': null, 'steps': []});
      expect(board.hasGeneration, isFalse);
      expect(board.steps, isEmpty);
    });
  });

  group('TheoryAnswer', () {
    test('toJson matches theory_exercises item', () {
      final answer = TheoryAnswer(
        cardId: 7,
        questionId: 11,
        exerciseType: TheoryExerciseType.question,
        result: TheoryResult.hint,
        startTime: DateTime.utc(2026, 1, 2, 3, 4, 5),
        endTime: DateTime.utc(2026, 1, 2, 3, 4, 9),
      );
      expect(answer.toJson(), {
        'theory_card_id': 7,
        'theory_question_id': 11,
        'exercise_type': 'theory_question',
        'result': 'hint',
        'start_time': '2026-01-02T03:04:05.000Z',
        'end_time': '2026-01-02T03:04:09.000Z',
      });
    });

    test('discovery has a null question id; local times go out as UTC', () {
      final answer = TheoryAnswer(
        cardId: 7,
        exerciseType: TheoryExerciseType.discovery,
        result: TheoryResult.success,
        startTime: DateTime.utc(2026, 1, 1),
        endTime: DateTime.utc(2026, 1, 1).toLocal(),
      );
      final json = answer.toJson();
      expect(json['theory_question_id'], isNull);
      expect(json['exercise_type'], 'theory_discovery');
      expect(json['result'], 'success');
      expect(json['end_time'], '2026-01-01T00:00:00.000Z');
    });

    test('fail result', () {
      expect(TheoryResult.fail.apiValue, 'fail');
    });
  });
}
