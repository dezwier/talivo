import 'dart:io';

import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';

void main() {
  test('talk catalog has unique ids and existing image assets', () {
    expect(kTalkTopics, hasLength(16));
    final ids = kTalkTopics.map((t) => t.id).toSet();
    expect(ids, hasLength(kTalkTopics.length));
    final assets = kTalkTopics.map((t) => t.assetPath).toSet();
    expect(assets, hasLength(kTalkTopics.length));
    expect(
      kTalkTopics.map((t) => t.id),
      contains('introduce_professionally'),
    );
    for (final topic in kTalkTopics) {
      expect(File(topic.assetPath).existsSync(), isTrue,
          reason: topic.assetPath);
      expect(topic.kickoff, isNotEmpty);
    }
    expect(File(kTalksFreeTalkAsset).existsSync(), isTrue);
    expect(File(kTalksContinueAsset).existsSync(), isTrue);
    expect(File(kTalksArticlesAsset).existsSync(), isTrue);
  });

  test('article kickoff includes title and blurb', () {
    final article = GrammarCatalogFeature(
      id: 9,
      name: 'past.tense',
      articleTitle: 'The past tense',
      articleDescription: 'How to talk about yesterday.',
      cefr: 'A2',
      lemmaCount: 4,
      articleRead: true,
    );
    final context = talkArticleKickoffContext(article);
    expect(context, contains('The past tense'));
    expect(context, contains('How to talk about yesterday.'));
    expect(context, contains('learner just read'));
  });
}
