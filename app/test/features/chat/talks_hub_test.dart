import 'dart:async';

import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_continue_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_free_talk_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_hub.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_loading_placeholder.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _article({
  required int id,
  required String title,
  bool read = true,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'feature.$id',
    articleTitle: title,
    articleDescription: 'A short blurb about $title.',
    cefr: 'A2',
    lemmaCount: 2,
    articleRead: read,
  );
}

AiConversationSummary _conversation(
  String title, {
  int id = 7,
  DateTime? updatedAt,
}) {
  return AiConversationSummary(
    id: id,
    languageCode: 'lt',
    cefrLevel: 'B1',
    title: title,
    updatedAt: updatedAt ?? DateTime.utc(2026, 9, 1, 12),
    preview: title,
  );
}

Widget _wrap(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

void _expectHubChrome(
  WidgetTester tester,
  Finder card, {
  bool requireClip = true,
}) {
  if (requireClip) {
    final clip = tester.widget<ClipRRect>(
      find.descendant(of: card, matching: find.byType(ClipRRect)).first,
    );
    expect(clip.borderRadius, BorderRadius.circular(LearnHubTileChrome.radius));
  }
  final boxes = tester.widgetList<DecoratedBox>(
    find.descendant(of: card, matching: find.byType(DecoratedBox)),
  );
  expect(
    boxes.any((box) {
      final decoration = box.decoration;
      return decoration is BoxDecoration &&
          decoration.boxShadow != null &&
          decoration.boxShadow!.isNotEmpty;
    }),
    isTrue,
  );
  expect(
    boxes.any((box) {
      final decoration = box.decoration;
      return decoration is BoxDecoration && decoration.border != null;
    }),
    isTrue,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TextEditingController topic;
  late FocusNode topicFocus;

  setUp(() {
    topic = TextEditingController();
    topicFocus = FocusNode();
  });

  tearDown(() {
    topic.dispose();
    topicFocus.dispose();
  });

  test('continue card relative labels', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final now = DateTime(2026, 9, 1, 18);
    expect(
      talksRelativeTalkedLabel(l10n, DateTime(2026, 9, 1, 9), now),
      l10n.talksLastTalkedToday,
    );
    expect(
      talksRelativeTalkedLabel(l10n, DateTime(2026, 8, 31, 9), now),
      l10n.talksLastTalkedYesterday,
    );
    expect(
      talksRelativeTalkedLabel(l10n, DateTime(2026, 8, 20, 9), now),
      '2026-08-20',
    );
  });

  testWidgets('loading hub hides real cards and pulses a skeleton',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          listLoading: true,
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pump();

    final context = tester.element(find.byType(TalksHub));
    final l10n = AppLocalizations.of(context)!;
    expect(
      find.byKey(const ValueKey<String>(TalksLoadingPlaceholder.keyName)),
      findsOneWidget,
    );
    expect(find.text(l10n.talksFreeTalkTitle), findsNothing);
    expect(find.byType(TalksTopicCard), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('loading skeleton stays mounted while list and articles load',
      (tester) async {
    final articles = Completer<List<GrammarCatalogFeature>>();
    Future<List<GrammarCatalogFeature>> loadArticles() => articles.future;
    final hubKey = GlobalKey<TalksHubState>();

    Widget hub({required bool listLoading}) {
      return _wrap(
        TalksHub(
          key: hubKey,
          languageName: 'Lithuanian',
          conversations: const [],
          listLoading: listLoading,
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          learningLanguageCode: 'lt',
          nativeLanguageCode: 'en',
          loadArticles: loadArticles,
        ),
      );
    }

    await tester.pumpWidget(hub(listLoading: true));
    await tester.pump();
    expect(find.byType(TalksLoadingPlaceholder), findsOneWidget);

    await tester.pumpWidget(hub(listLoading: false));
    await tester.pump();
    expect(find.byType(TalksLoadingPlaceholder), findsOneWidget);
    expect(find.byType(TalksFreeTalkCard), findsNothing);

    articles.complete(const []);
    await tester.pumpAndSettle();
    expect(find.byType(TalksLoadingPlaceholder), findsNothing);
    expect(find.byType(TalksFreeTalkCard), findsOneWidget);
  });

  testWidgets('hub cards use course/cards chrome with photo fills',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: [_conversation('Weekend plans')],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: [_article(id: 1, title: 'Past tense')],
        ),
      ),
    );
    await tester.pumpAndSettle();

    _expectHubChrome(tester, find.byType(TalksFreeTalkCard));
    _expectHubChrome(tester, find.byType(TalksContinueCard));
    _expectHubChrome(tester, find.byType(TalksTopicCard).first);

    await tester.scrollUntilVisible(
      find.text('Past tense'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byType(Image), findsWidgets);
    final articleCard = find
        .ancestor(
          of: find.text('Past tense'),
          matching: find.byType(SizedBox),
        )
        .first;
    _expectHubChrome(tester, articleCard);
    expect(
      tester.widgetList<Image>(find.descendant(
        of: find.byType(TalksTopicCard).first,
        matching: find.byType(Image),
      )),
      isNotEmpty,
    );
  });

  testWidgets('hub shows For you content and Tips', (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(TalksHub));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.talksFreeTalkTitle), findsOneWidget);
    expect(find.byType(TipsBadgeButton), findsOneWidget);
    expect(find.text(l10n.chatHistory), findsNothing);
    expect(find.byKey(const ValueKey<String>('talks-hub-tab-for-you')),
        findsNothing);
    expect(tester.getTopLeft(find.byType(HubGreeting)).dy, 12);
    expect(find.byType(ChatTitleBar), findsNothing);
    final forYouCard = tester.getSize(find.byType(TalksTopicCard).first);
    expect(forYouCard.width, forYouCard.height);

    await tester.tap(find.text(l10n.talksSeeAll).first);
    await tester.pumpAndSettle();
    final rolePlayCatalog =
        find.byKey(const ValueKey<String>('talks-role-play-catalog'));
    expect(rolePlayCatalog, findsOneWidget);
    expect(
      find.descendant(
        of: rolePlayCatalog,
        matching: find.text(l10n.talksCategoryRolePlay),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: rolePlayCatalog,
        matching: find.text(l10n.navChat),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: rolePlayCatalog,
        matching: find.text(l10n.talksRecommended),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: rolePlayCatalog,
        matching: find.text(l10n.talksArticlesYouRead),
      ),
      findsNothing,
    );
    expect(find.byKey(const ValueKey<String>('talks-thread-dismiss')),
        findsOneWidget);
    final catalogCard = tester.getSize(find.byType(TalksTopicCard).last);
    expect(catalogCard.width, catalogCard.height);

    await tester
        .tap(find.byKey(const ValueKey<String>('talks-thread-dismiss')));
    await tester.pumpAndSettle();
    expect(rolePlayCatalog, findsNothing);
    expect(find.text(l10n.talksFreeTalkTitle), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(l10n.talksArticlesEmpty),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(l10n.talksArticlesEmpty), findsOneWidget);
    await tester.tap(find.text(l10n.talksSeeAll).last);
    await tester.pumpAndSettle();
    final articlesCatalog =
        find.byKey(const ValueKey<String>('talks-articles-catalog'));
    expect(articlesCatalog, findsOneWidget);
    expect(
      find.descendant(
        of: articlesCatalog,
        matching: find.text(l10n.talksArticlesYouRead),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: articlesCatalog,
        matching: find.text(l10n.navChat),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: articlesCatalog,
        matching: find.byType(TalksTopicCard),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: articlesCatalog,
        matching: find.text(l10n.talksLetAiPick),
      ),
      findsNothing,
    );
  });

  testWidgets('typed topic send and empty article AI pick', (tester) async {
    var sentTopic = false;
    var surprise = false;
    TalkTopic? selectedTopic;
    GrammarCatalogFeature? selectedArticle;
    var continued = false;

    final articles = [
      _article(id: 1, title: 'Past tense'),
      _article(id: 2, title: 'Questions'),
    ];

    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: [_conversation('Weekend plans')],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () => sentTopic = true,
          onSurpriseMe: () => surprise = true,
          onSelectTopic: (topic) => selectedTopic = topic,
          onSelectArticle: (article) => selectedArticle = article,
          onContinue: () => continued = true,
          onOpenConversation: (_) {},
          articlesOverride: articles,
          pickArticle: (items) => items.first,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(TalksHub));
    final l10n = AppLocalizations.of(context)!;

    expect(find.text(l10n.talksArticlesEmpty), findsNothing);

    await tester.enterText(find.byType(TextField), 'Football');
    await tester.pump();
    await tester.tap(find.byTooltip(l10n.chatWrite));
    await tester.pump();
    expect(sentTopic, isTrue);

    await tester.tap(find.text(l10n.talksSurpriseMe));
    await tester.pump();
    expect(surprise, isTrue);

    final topicCard = find.byType(TalksTopicCard).first;
    // Card may be only partly on-screen; ensureVisible scrolls so the tap
    // center lands inside the test viewport.
    await tester.ensureVisible(topicCard);
    await tester.pumpAndSettle();
    await tester.tap(topicCard);
    await tester.pump();
    expect(selectedTopic?.id, 'order_cafe');

    final continueBtn = find.byKey(const ValueKey<String>('talks-last-chat'));
    await tester.ensureVisible(continueBtn);
    await tester.pumpAndSettle();
    await tester.tap(continueBtn);
    await tester.pump();
    expect(continued, isTrue);

    await tester.ensureVisible(find.text('Past tense'));
    await tester.pumpAndSettle();
    expect(find.text('Past tense'), findsOneWidget);
    expect(find.text(l10n.talksLetAiPick), findsOneWidget);

    await tester.tap(find.text(l10n.talksLetAiPick));
    await tester.pump();
    expect(selectedArticle?.displayTitle, 'Past tense');

    await tester.tap(find.text(l10n.talksSeeAll).last);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('talks-articles-catalog')),
        matching: find.text(l10n.talksLetAiPick),
      ),
      findsNothing,
    );
  });

  testWidgets('Chat history drawer shows timing and levels', (tester) async {
    int? opened;
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: [
            _conversation('Weekend plans',
                updatedAt: DateTime.utc(2026, 8, 20, 12)),
            _conversation(
              'Café',
              id: 8,
              updatedAt: DateTime.utc(2026, 8, 18, 9),
            ),
          ],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (id) => opened = id,
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(TalksHub));
    final l10n = AppLocalizations.of(context)!;
    expect(find.text(l10n.talksLastChat), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('talks-history')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('talks-history')));
    await tester.pumpAndSettle();

    final drawer = find.byKey(const ValueKey<String>('talks-history-drawer'));
    expect(drawer, findsOneWidget);
    expect(find.text('2026-08-20'), findsOneWidget);
    expect(find.text('2026-08-18'), findsOneWidget);
    expect(find.text('B1'), findsWidgets);

    await tester.tap(find.widgetWithText(ListTile, 'Weekend plans'));
    await tester.pumpAndSettle();
    expect(opened, 7);
    expect(drawer, findsNothing);
  });

  testWidgets('See all catalog slides away from the left edge', (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(TalksHub));
    final l10n = AppLocalizations.of(context)!;
    await tester.tap(find.text(l10n.talksSeeAll).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('talks-role-play-catalog')),
        findsOneWidget);

    await tester.dragFrom(const Offset(8, 400), const Offset(280, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('talks-role-play-catalog')),
        findsNothing);
  });

  testWidgets('Talks header sits at the Course inset and scrolls with content',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final header = find.byType(HubGreeting, skipOffstage: false);
    expect(tester.getTopLeft(header).dy, 12);
    expect(tester.getTopLeft(header).dx, 16);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -180));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(header).dy, lessThan(12));
  });

  testWidgets('the greeting sits directly above Free talk', (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.byType(TalksFreeTalkCard)).dy,
      greaterThan(tester.getBottomLeft(find.byType(HubGreeting)).dy),
    );
    expect(find.byType(HubGreeting), findsOneWidget);
    expect(
      find.text('Practice your Lithuanian conversation skills'),
      findsOneWidget,
    );
  });

  testWidgets('scrollToTop returns the hub list to the start', (tester) async {
    final key = GlobalKey<TalksHubState>();
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          key: key,
          languageName: 'Lithuanian',
          conversations: const [],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listFinder = find.byKey(const ValueKey<String>('talks-hub-list'));
    final controller = tester.widget<ListView>(listFinder).controller!;
    await tester.drag(listFinder, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));

    key.currentState!.scrollToTop();
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  testWidgets('scrollToTop returns the See all catalog to the start',
      (tester) async {
    final key = GlobalKey<TalksHubState>();
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          key: key,
          languageName: 'Lithuanian',
          conversations: const [],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = AppLocalizations.of(tester.element(find.byType(TalksHub)))!;
    await tester.tap(find.text(l10n.talksSeeAll).first);
    await tester.pumpAndSettle();

    final listFinder = find.byKey(const ValueKey<String>('talks-catalog-list'));
    final controller = tester.widget<ListView>(listFinder).controller!;
    await tester.drag(listFinder, const Offset(0, -240));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));

    key.currentState!.scrollToTop();
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });

  testWidgets('tapping the topic field then outside dismisses focus',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await tester.pumpWidget(
        _wrap(
          TalksHub(
            languageName: 'Lithuanian',
            conversations: const [],
            topicController: topic,
            topicFocus: topicFocus,
            recording: false,
            sending: false,
            nothingRecorded: false,
            onMic: () {},
            onSendTopic: () {},
            onSurpriseMe: () {},
            onSelectTopic: (_) {},
            onSelectArticle: (_) {},
            onContinue: () {},
            onOpenConversation: (_) {},
            articlesOverride: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(topicFocus.hasFocus, isTrue);

      await tester.tap(find.byType(HubGreeting));
      await tester.pump();
      expect(topicFocus.hasFocus, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('scrolling the hub dismisses the topic field keyboard',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await tester.binding.setSurfaceSize(const Size(400, 480));
    try {
      await tester.pumpWidget(
        _wrap(
          TalksHub(
            languageName: 'Lithuanian',
            conversations: const [],
            topicController: topic,
            topicFocus: topicFocus,
            recording: false,
            sending: false,
            nothingRecorded: false,
            onMic: () {},
            onSendTopic: () {},
            onSurpriseMe: () {},
            onSelectTopic: (_) {},
            onSelectArticle: (_) {},
            onContinue: () {},
            onOpenConversation: (_) {},
            articlesOverride: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final list = tester.widget<ListView>(
        find.byKey(const ValueKey<String>('talks-hub-list')),
      );
      expect(
        list.keyboardDismissBehavior,
        ScrollViewKeyboardDismissBehavior.onDrag,
      );

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(topicFocus.hasFocus, isTrue);

      await tester.drag(
        find.byKey(const ValueKey<String>('talks-hub-list')),
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();
      expect(topicFocus.hasFocus, isFalse);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await tester.binding.setSurfaceSize(null);
    }
  });

  testWidgets('non-admin topic field is read-only and shows a coming soon hint',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          topicController: topic,
          topicFocus: topicFocus,
          recording: false,
          sending: false,
          nothingRecorded: false,
          onMic: () {},
          onSendTopic: () {},
          onSurpriseMe: () {},
          onSelectTopic: (_) {},
          onSelectArticle: (_) {},
          onContinue: () {},
          onOpenConversation: (_) {},
          articlesOverride: const [],
          canChat: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.readOnly, isTrue);
    expect(field.canRequestFocus, isFalse);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(topicFocus.hasFocus, isFalse);
    expect(
      find.byKey(const ValueKey<String>(TalksFreeTalkCard.comingSoonHintKey)),
      findsOneWidget,
    );
  });
}
