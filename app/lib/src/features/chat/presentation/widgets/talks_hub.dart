import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_articles_section.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_continue_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_free_talk_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_history_list.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_hub_tab_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const int kTalksRecommendedCount = 5;

typedef TalksArticlesLoader = Future<List<GrammarCatalogFeature>> Function();

class TalksHub extends StatefulWidget {
  const TalksHub({
    super.key,
    required this.languageName,
    required this.conversations,
    required this.selectedCefr,
    required this.onCefrChanged,
    required this.modality,
    required this.onModalityChanged,
    required this.topicController,
    required this.topicFocus,
    required this.recording,
    required this.sending,
    required this.nothingRecorded,
    required this.onMic,
    required this.onSendTopic,
    required this.onSurpriseMe,
    required this.onSelectTopic,
    required this.onSelectArticle,
    required this.onContinue,
    required this.onOpenConversation,
    this.learningLanguageCode,
    this.nativeLanguageCode,
    this.articlesOverride,
    this.loadArticles,
    this.pickArticle,
    this.enabled = true,
    this.now,
  });

  final String? languageName;
  final List<AiConversationSummary> conversations;
  final String selectedCefr;
  final ValueChanged<String> onCefrChanged;
  final ChatReplyModality modality;
  final ValueChanged<ChatReplyModality> onModalityChanged;
  final TextEditingController topicController;
  final FocusNode topicFocus;
  final bool recording;
  final bool sending;
  final bool nothingRecorded;
  final VoidCallback onMic;
  final VoidCallback onSendTopic;
  final VoidCallback onSurpriseMe;
  final ValueChanged<TalkTopic> onSelectTopic;
  final ValueChanged<GrammarCatalogFeature> onSelectArticle;
  final VoidCallback onContinue;
  final ValueChanged<int> onOpenConversation;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final List<GrammarCatalogFeature>? articlesOverride;
  final TalksArticlesLoader? loadArticles;
  final GrammarCatalogFeature Function(List<GrammarCatalogFeature>)?
      pickArticle;
  final bool enabled;
  final DateTime? now;

  @override
  State<TalksHub> createState() => _TalksHubState();
}

class _TalksHubState extends State<TalksHub> {
  TalksHubTab _tab = TalksHubTab.forYou;
  List<GrammarCatalogFeature> _articles = const [];
  bool _articlesLoading = false;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    if (widget.articlesOverride != null) {
      _articles = widget.articlesOverride!;
    } else {
      unawaited(_loadReadArticles());
    }
  }

  @override
  void didUpdateWidget(covariant TalksHub oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.articlesOverride != null) {
      _articles = widget.articlesOverride!;
      _articlesLoading = false;
      return;
    }
    if (oldWidget.learningLanguageCode != widget.learningLanguageCode ||
        oldWidget.nativeLanguageCode != widget.nativeLanguageCode ||
        oldWidget.loadArticles != widget.loadArticles) {
      unawaited(_loadReadArticles());
    }
  }

  Future<void> _loadReadArticles() async {
    final seq = ++_loadSeq;
    final loader = widget.loadArticles;
    final learning = widget.learningLanguageCode?.trim();
    final native = widget.nativeLanguageCode?.trim();
    if (loader == null &&
        (learning == null ||
            learning.isEmpty ||
            native == null ||
            native.isEmpty)) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _articles = const [];
        _articlesLoading = false;
      });
      return;
    }
    setState(() => _articlesLoading = true);
    try {
      final features = loader != null
          ? await loader()
          : await GrammarCatalogService.getFeatures(
              learningLanguageCode: learning!,
              nativeLanguageCode: native!,
            );
      final read = features.where((f) => f.articleRead).toList();
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _articles = read;
        _articlesLoading = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _articles = const [];
        _articlesLoading = false;
      });
    }
  }

  void _onAiPick() {
    if (_articles.isEmpty || !widget.enabled) return;
    final picker =
        widget.pickArticle ?? (items) => items[Random().nextInt(items.length)];
    widget.onSelectArticle(picker(_articles));
  }

  @override
  Widget build(BuildContext context) {
    return _buildTabBody();
  }

  Widget _hubHeader() {
    return _TalksHubHeader(
      conversations: widget.conversations,
      selected: _tab,
      onTabChanged: (tab) => setState(() => _tab = tab),
      onOpenConversation: widget.onOpenConversation,
    );
  }

  Widget _buildTabBody() {
    switch (_tab) {
      case TalksHubTab.forYou:
        return _ForYouTab(
          header: _hubHeader(),
          languageName: widget.languageName,
          conversations: widget.conversations,
          selectedCefr: widget.selectedCefr,
          onCefrChanged: widget.onCefrChanged,
          modality: widget.modality,
          onModalityChanged: widget.onModalityChanged,
          topicController: widget.topicController,
          topicFocus: widget.topicFocus,
          recording: widget.recording,
          sending: widget.sending,
          nothingRecorded: widget.nothingRecorded,
          onMic: widget.onMic,
          onSendTopic: widget.onSendTopic,
          onSurpriseMe: widget.onSurpriseMe,
          onSelectTopic: widget.onSelectTopic,
          onSelectArticle: widget.onSelectArticle,
          onAiPick: _onAiPick,
          onContinue: widget.onContinue,
          onSeeAll: () => setState(() => _tab = TalksHubTab.explore),
          articles: _articles,
          articlesLoading: _articlesLoading,
          enabled: widget.enabled,
          now: widget.now,
        );
      case TalksHubTab.explore:
        return _ExploreTab(
          header: _hubHeader(),
          articles: _articles,
          articlesLoading: _articlesLoading,
          onSelectTopic: widget.onSelectTopic,
          onSelectArticle: widget.onSelectArticle,
          onAiPick: _onAiPick,
          enabled: widget.enabled,
        );
      case TalksHubTab.history:
        return TalksHistoryList(
          header: _hubHeader(),
          conversations: widget.conversations,
          onSelect: widget.onOpenConversation,
        );
    }
  }
}

class _TalksHubHeader extends StatelessWidget {
  const _TalksHubHeader({
    required this.conversations,
    required this.selected,
    required this.onTabChanged,
    required this.onOpenConversation,
  });

  final List<AiConversationSummary> conversations;
  final TalksHubTab selected;
  final ValueChanged<TalksHubTab> onTabChanged;
  final ValueChanged<int> onOpenConversation;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChatTitleBar(
            conversations: conversations,
            activeId: null,
            onSelect: onOpenConversation,
            showHistory: false,
          ),
          const SizedBox(height: 12),
          TalksHubTabBar(
            selected: selected,
            onChanged: onTabChanged,
          ),
        ],
      ),
    );
  }
}

class _ForYouTab extends StatelessWidget {
  const _ForYouTab({
    required this.header,
    required this.languageName,
    required this.conversations,
    required this.selectedCefr,
    required this.onCefrChanged,
    required this.modality,
    required this.onModalityChanged,
    required this.topicController,
    required this.topicFocus,
    required this.recording,
    required this.sending,
    required this.nothingRecorded,
    required this.onMic,
    required this.onSendTopic,
    required this.onSurpriseMe,
    required this.onSelectTopic,
    required this.onSelectArticle,
    required this.onAiPick,
    required this.onContinue,
    required this.onSeeAll,
    required this.articles,
    required this.articlesLoading,
    required this.enabled,
    required this.now,
  });

  final Widget header;
  final String? languageName;
  final List<AiConversationSummary> conversations;
  final String selectedCefr;
  final ValueChanged<String> onCefrChanged;
  final ChatReplyModality modality;
  final ValueChanged<ChatReplyModality> onModalityChanged;
  final TextEditingController topicController;
  final FocusNode topicFocus;
  final bool recording;
  final bool sending;
  final bool nothingRecorded;
  final VoidCallback onMic;
  final VoidCallback onSendTopic;
  final VoidCallback onSurpriseMe;
  final ValueChanged<TalkTopic> onSelectTopic;
  final ValueChanged<GrammarCatalogFeature> onSelectArticle;
  final VoidCallback onAiPick;
  final VoidCallback onContinue;
  final VoidCallback onSeeAll;
  final List<GrammarCatalogFeature> articles;
  final bool articlesLoading;
  final bool enabled;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final recommended = kTalkTopics.take(kTalksRecommendedCount).toList();
    return ListView(
      children: [
        header,
        TalksFreeTalkCard(
          languageName: languageName,
          topicController: topicController,
          topicFocus: topicFocus,
          selectedCefr: selectedCefr,
          onCefrChanged: onCefrChanged,
          modality: modality,
          onModalityChanged: onModalityChanged,
          recording: recording,
          sending: sending,
          nothingRecorded: nothingRecorded,
          onMic: onMic,
          onSendTopic: onSendTopic,
          onSurpriseMe: onSurpriseMe,
          enabled: enabled,
        ),
        if (conversations.isNotEmpty)
          TalksContinueCard(
            conversation: conversations.first,
            onContinue: onContinue,
            now: now,
            enabled: enabled,
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.talksRecommended,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              TextButton(
                onPressed: onSeeAll,
                child: Text(l10n.talksSeeAll),
              ),
            ],
          ),
        ),
        TalksTopicCarousel(
          topics: recommended,
          onSelect: onSelectTopic,
          enabled: enabled,
        ),
        TalksArticlesSection(
          articles: articles,
          loading: articlesLoading,
          onSelect: onSelectArticle,
          onAiPick: onAiPick,
          enabled: enabled,
          limit: 6,
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _ExploreTab extends StatelessWidget {
  const _ExploreTab({
    required this.header,
    required this.articles,
    required this.articlesLoading,
    required this.onSelectTopic,
    required this.onSelectArticle,
    required this.onAiPick,
    required this.enabled,
  });

  final Widget header;
  final List<GrammarCatalogFeature> articles;
  final bool articlesLoading;
  final ValueChanged<TalkTopic> onSelectTopic;
  final ValueChanged<GrammarCatalogFeature> onSelectArticle;
  final VoidCallback onAiPick;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        header,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Text(
            l10n.talksRecommended,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = (constraints.maxWidth - 12) / 2;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final topic in kTalkTopics)
                    TalksTopicCard(
                      topic: topic,
                      width: width,
                      height: 210,
                      onTap: enabled ? () => onSelectTopic(topic) : null,
                    ),
                ],
              );
            },
          ),
        ),
        TalksArticlesSection(
          articles: articles,
          loading: articlesLoading,
          onSelect: onSelectArticle,
          onAiPick: onAiPick,
          enabled: enabled,
        ),
      ],
    );
  }
}
