import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_continue_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_hub.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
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

AiConversationSummary _conversation(String title) {
  return AiConversationSummary(
    id: 7,
    languageCode: 'lt',
    cefrLevel: 'B1',
    title: title,
    updatedAt: DateTime.utc(2026, 9, 1, 12),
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

  testWidgets('hub tabs switch For you, Explore, and History', (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          modality: ChatReplyModality.voice,
          onModalityChanged: (_) {},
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
    expect(tester.getTopLeft(find.byType(ChatTitleBar)).dy, 12);
    final forYouCard = tester.getSize(find.byType(TalksTopicCard).first);
    expect(forYouCard.width, forYouCard.height);

    await tester
        .tap(find.byKey(const ValueKey<String>('talks-hub-tab-explore')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.talksTopicOrderCafe), findsWidgets);
    expect(find.text(l10n.talksFreeTalkTitle), findsNothing);
    final exploreCard = tester.getSize(find.byType(TalksTopicCard).first);
    expect(exploreCard.width, exploreCard.height);

    await tester
        .tap(find.byKey(const ValueKey<String>('talks-hub-tab-history')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.chatNoConversations), findsOneWidget);

    await tester
        .tap(find.byKey(const ValueKey<String>('talks-hub-tab-for-you')));
    await tester.pumpAndSettle();
    expect(find.text(l10n.talksFreeTalkTitle), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(l10n.talksArticlesEmpty),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(l10n.talksArticlesEmpty), findsOneWidget);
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
          modality: ChatReplyModality.text,
          onModalityChanged: (_) {},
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

    await tester.tap(find.text(l10n.talksTopicOrderCafe).first);
    await tester.pump();
    expect(selectedTopic?.id, 'order_cafe');

    await tester.tap(find.text(l10n.talksContinue));
    await tester.pump();
    expect(continued, isTrue);

    await tester.scrollUntilVisible(
      find.text('Past tense'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Past tense'), findsOneWidget);
    expect(find.text(l10n.talksLetAiPick), findsOneWidget);

    await tester.tap(find.text(l10n.talksLetAiPick));
    await tester.pump();
    expect(selectedArticle?.displayTitle, 'Past tense');
  });

  testWidgets('history tab lists conversations', (tester) async {
    int? opened;
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: [_conversation('Weekend plans')],
          modality: ChatReplyModality.voice,
          onModalityChanged: (_) {},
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

    await tester
        .tap(find.byKey(const ValueKey<String>('talks-hub-tab-history')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weekend plans'));
    await tester.pump();
    expect(opened, 7);
  });

  testWidgets('For you tab marks For you as selected', (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          modality: ChatReplyModality.voice,
          onModalityChanged: (_) {},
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
    final semantics = tester.getSemantics(
      find.byKey(const ValueKey<String>('talks-hub-tab-for-you')),
    );
    expect(semantics.hasFlag(SemanticsFlag.isSelected), isTrue);
  });

  testWidgets('Talks header sits at the Course inset and scrolls with content',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        TalksHub(
          languageName: 'Lithuanian',
          conversations: const [],
          modality: ChatReplyModality.voice,
          onModalityChanged: (_) {},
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

    final header = find.byType(ChatTitleBar, skipOffstage: false);
    expect(tester.getTopLeft(header).dy, 12);
    expect(tester.getTopLeft(header).dx, 16);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -180));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(header).dy, lessThan(12));
  });
}
