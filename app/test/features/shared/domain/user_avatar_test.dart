import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_account/lfd_account.dart' show LfdAvatar;

Map<String, dynamic> _json({String? avatar}) => {
      'id': 7,
      'username': 'ann',
      'lang_native': 'en',
      'created_at': '2026-01-01T00:00:00',
      if (avatar != null) 'avatar': avatar,
    };

void main() {
  test('the user carries the avatar id and keeps it through toJson', () {
    final user = User.fromJson(_json(avatar: 'a07'));
    expect(user.avatar, 'a07');
    expect(User.fromJson(user.toJson()).avatar, 'a07');
    expect(user.toJson().containsKey('image_url'), isFalse);
  });

  test('a cached user from before avatars has none', () {
    expect(User.fromJson({..._json(), 'image_url': '/assets/users/7-ab.webp'}).avatar, isNull);
  });

  testWidgets('a user without an avatar still gets one drawn', (tester) async {
    final user = User.fromJson(_json());
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Center(child: LfdAvatar(id: user.avatar, seed: user.id, size: 40)),
    ));
    expect(tester.getSize(find.byType(LfdAvatar)), const Size(40, 40));
  });
}
