import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/grammar_breakdown_button.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

import '../support/pump_app.dart';

void main() {
  late AuthProvider auth;
  late List<(String, Map<String, String>)> asked;
  late bool made;
  GrammarBreakdownResult? unfolded;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    asked = [];
    unfolded = null;
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 1, username: 'tester', email: 'tester@example.com', langNative: 'nl',
        langLearning: 'ee', createdAt: '2026-01-01T00:00:00Z',
      ));
    GrammarBreakdownService.debugGet = (path, query) async {
      asked.add((path, query));
      if (path.endsWith('/exists')) return {'exists': made};
      if (!made) throw ApiException('not found', statusCode: 404);
      return {
        'breakdown': [
          {'word_group': 'maja', 'explanation': 'huis'},
        ],
      };
    };
  });
  tearDown(() {
    GrammarBreakdownService.debugGet = null;
    auth.dispose();
  });

  Future<void> pump(WidgetTester tester) async {
    await pumpLocalizedApp(
      tester,
      GrammarBreakdownButton(lemmaId: 5, onToggleExpand: (result) => unfolded = result),
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
    );
    await tester.pumpAndSettle();
  }

  testWidgets('without a breakdown on the server there is no button', (tester) async {
    made = false;
    await pump(tester);
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('one on the server unfolds; the app only reads, never has one made', (tester) async {
    made = true;
    await pump(tester);
    await tester.tap(find.byType(InkWell));
    await tester.pumpAndSettle();
    expect(unfolded!.breakdown.single.wordGroup, 'maja');
    final reads = asked.where((call) => !call.$1.endsWith('/exists')).toList();
    expect(reads, hasLength(1));
    expect(reads.single.$2['only_from_db'], 'true');
  });

  test('a missing breakdown comes back empty after one read', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    made = false;
    final result = await GrammarBreakdownService.getBreakdown(
      lemmaId: 5, explanationLanguageCode: 'nl', userId: 1,
    );
    expect(result.breakdown, isEmpty);
    expect(asked, hasLength(1));
    expect(asked.single.$2['only_from_db'], 'true');
  });
}
