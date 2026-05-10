import 'package:archipelago/src/features/learn/domain/concept_id_json.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('conceptIdFromJson', () {
    test('prefers id when present', () {
      expect(
        conceptIdFromJson({'id': 12, 'concept_id': 99}),
        12,
      );
    });

    test('falls back to concept_id when id missing', () {
      expect(
        conceptIdFromJson({'concept_id': 45}),
        45,
      );
    });

    test('returns null when both ids are missing', () {
      expect(
        conceptIdFromJson({'term': 'hello'}),
        isNull,
      );
    });
  });

  group('conceptIdAsIntFromJson', () {
    test('returns int as is', () {
      expect(
        conceptIdAsIntFromJson({'id': 7}),
        7,
      );
    });

    test('parses string ids to int', () {
      expect(
        conceptIdAsIntFromJson({'concept_id': '18'}),
        18,
      );
    });

    test('returns null for unparsable id string', () {
      expect(
        conceptIdAsIntFromJson({'id': 'abc'}),
        isNull,
      );
    });
  });

  group('conceptIdsEqual', () {
    test('compares mixed numeric/string ids', () {
      expect(conceptIdsEqual(11, '11'), isTrue);
    });

    test('returns false when either id is null', () {
      expect(conceptIdsEqual(null, 1), isFalse);
      expect(conceptIdsEqual(1, null), isFalse);
    });
  });
}
