import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home.dart';

void main() {
  test('a tapped trophy_awarded push opens its trophy (as the bell does)', () {
    expect(
      appHomePushTrophyId('trophy_awarded', {'type': 'trophy_awarded', 'trophy_id': '42'}),
      42,
    );
  });

  test('no trophy for other types or a missing id', () {
    expect(appHomePushTrophyId('cards_due', {'trophy_id': '42'}), isNull);
    expect(appHomePushTrophyId('trophy_awarded', {'type': 'trophy_awarded'}), isNull);
    expect(appHomePushTrophyId('trophy_awarded', {'trophy_id': 'x'}), isNull);
  });
}
