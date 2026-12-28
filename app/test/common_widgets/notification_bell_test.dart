import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_notifications/inbox.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/notification_bell.dart';
import 'package:archipelago/src/features/shared/domain/user_notification.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';

import '../support/pump_app.dart';

void main() {
  testWidgets('a tapped cards-due row says how many cards of each kind are due', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final store = UserNotificationStore();
    addTearDown(store.dispose);
    Map<String, dynamic>? tapped;
    await pumpLocalizedApp(
      tester,
      NotificationBell(onTapItem: (_, payload) => tapped = payload),
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<UserNotificationStore>.value(value: store),
      ],
    );
    final row = UserNotificationItem.fromJson(const {
      'id': 1,
      'type': 'cards_due',
      'read': false,
      'created_at': '2026-12-01T10:00:00',
      'due_words_count': 0,
      'due_sentences_count': 12,
    });

    // Read, and back from the disk cache.
    final bell = tester.widget<InboxBell<UserNotificationItem>>(find.byType(InboxBell<UserNotificationItem>));
    bell.onTap(UserNotificationItem.fromJson(row.markedRead().toJson()));

    expect(tapped, {'due_words_count': 0, 'due_sentences_count': 12});
  });
}
