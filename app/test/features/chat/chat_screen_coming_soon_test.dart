import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/chat/data/chat_service.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/screens/chat_screen.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_coming_soon.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_free_talk_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

User _user({bool isAdmin = false, bool isSubscriber = false}) {
  return User(
    id: 1,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'en',
    langLearning: 'lt',
    createdAt: '2026-01-01T00:00:00Z',
    isAdmin: isAdmin,
    isSubscriber: isSubscriber,
  );
}

class _FakeChatService extends ChatService {
  int createCalls = 0;
  int listCalls = 0;

  @override
  Future<List<AiConversationSummary>> listConversations(
      String languageCode) async {
    listCalls += 1;
    return const [];
  }

  @override
  Future<AiConversationDetail> createConversation({
    required String languageCode,
    required String modality,
    required String cefrLevel,
    required String opener,
    String? topic,
    String? context,
  }) async {
    createCalls += 1;
    return AiConversationDetail(
      id: 1,
      languageCode: languageCode,
      cefrLevel: cefrLevel,
      title: topic,
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
      messages: const [],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpChat(
    WidgetTester tester, {
    required User user,
    required _FakeChatService service,
  }) async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(user);
    final languages = LanguagesProvider();
    final cefrProgress = CefrProgressProvider(
      auth,
      loader: (_) async => const CefrProgress.empty('lt'),
    );
    final controller = ChatController(service: service);
    addTearDown(auth.dispose);
    addTearDown(languages.dispose);
    addTearDown(cefrProgress.dispose);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<LanguagesProvider>.value(value: languages),
          ChangeNotifierProvider<CefrProgressProvider>.value(
            value: cefrProgress,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ChatScreen(
              isCurrentTab: true,
              controller: controller,
              articlesOverride: const [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('coming soon panel shows title and body', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: TalksComingSoonPanel()),
      ),
    );
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.talksComingSoonTitle), findsOneWidget);
    expect(find.text(l10n.talksComingSoonBody), findsOneWidget);
  });

  testWidgets('free user sees coming soon instead of starting a chat',
      (tester) async {
    final service = _FakeChatService();
    await pumpChat(tester, user: _user(), service: service);

    await tester.tap(find.byType(TalksTopicCard).first);
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      find.byKey(const ValueKey<String>(TalksComingSoonPanel.keyName)),
      findsOneWidget,
    );
    expect(find.text(l10n.talksComingSoonTitle), findsOneWidget);
    expect(service.createCalls, 0);
    expect(service.listCalls, 0);
  });

  testWidgets('premium user sees coming soon instead of starting a chat',
      (tester) async {
    final service = _FakeChatService();
    await pumpChat(
      tester,
      user: _user(isSubscriber: true),
      service: service,
    );

    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.tap(find.text(l10n.talksSurpriseMe));
    await tester.pumpAndSettle();

    expect(find.text(l10n.talksComingSoonTitle), findsOneWidget);
    expect(service.createCalls, 0);
    expect(service.listCalls, 0);
  });

  testWidgets('admin can start a conversation', (tester) async {
    final service = _FakeChatService();
    await pumpChat(tester, user: _user(isAdmin: true), service: service);

    await tester.tap(find.byType(TalksTopicCard).first);
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.talksComingSoonTitle), findsNothing);
    expect(service.createCalls, 1);
    expect(service.listCalls, greaterThan(0));
  });

  testWidgets('non-admin topic field shows an in-place coming soon hint',
      (tester) async {
    final service = _FakeChatService();
    await pumpChat(tester, user: _user(), service: service);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.readOnly, isTrue);
    expect(field.canRequestFocus, isFalse);

    await tester.tap(find.byType(TextField));
    await tester.pump();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      find.byKey(const ValueKey<String>(TalksFreeTalkCard.comingSoonHintKey)),
      findsOneWidget,
    );
    expect(find.text(l10n.talksComingSoonTitle), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>(TalksComingSoonPanel.keyName)),
      findsNothing,
    );
    expect(service.createCalls, 0);
    expect(service.listCalls, 0);
  });

  testWidgets('coming soon overlay dismisses back to the hub', (tester) async {
    final service = _FakeChatService();
    await pumpChat(tester, user: _user(), service: service);

    await tester.tap(find.byType(TalksTopicCard).first);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>(TalksComingSoonPanel.keyName)),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey<String>('talks-thread-dismiss')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>(TalksComingSoonPanel.keyName)),
      findsNothing,
    );
    expect(find.byType(TalksTopicCard), findsWidgets);
  });
}
