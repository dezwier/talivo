import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

User _user(int id) => User(
      id: id,
      username: 'tester$id',
      email: 'tester$id@example.com',
      langNative: 'en',
      createdAt: '2026-01-01T00:00:00Z',
    );

void main() {
  test('userDataKey follows the signed-in account', () {
    final auth = AuthProvider();
    auth.debugSetCurrentUserForTest(null);
    expect(auth.userDataKey, isNull);

    auth.debugSetCurrentUserForTest(_user(1));
    final first = auth.userDataKey;
    expect(first, isNotNull);

    // Same account, updated profile: per-user state stays.
    auth.debugSetCurrentUserForTest(_user(1));
    expect(auth.userDataKey, first);

    auth.debugSetCurrentUserForTest(_user(2));
    expect(auth.userDataKey, isNot(first));
  });
}
