import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_articles_section.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_catalog_page.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_continue_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_free_talk_card.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_history_drawer.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_loading_placeholder.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_thread_dismiss_swipe.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_topic_card.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

part 'talks_hub_tutorial.dart';

const int kTalksRecommendedCount = 5;

typedef TalksArticlesLoader = Future<List<GrammarCatalogFeature>> Function();

class TalksHub extends StatefulWidget {
  const TalksHub({
    super.key,
    required this.languageName,
    required this.conversations,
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
    this.listLoading = false,
    this.trackSection,
  });

  final String? languageName;
  final List<AiConversationSummary> conversations;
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
  final bool listLoading;

  /// Communication CEFR track, shown under the title bar of the For You list.
  final Widget? trackSection;

  @override
  State<TalksHub> createState() => TalksHubState();
}

enum _TalksSeeAll { none, rolePlay, articles }

class TalksHubState extends State<TalksHub> {
  List<GrammarCatalogFeature> _articles = const [];
  late bool _articlesLoading = widget.articlesOverride == null;
  _TalksSeeAll _seeAll = _TalksSeeAll.none;
  int _loadSeq = 0;
  final ScrollController _hubScroll = ScrollController();
  final ScrollController _catalogScroll = ScrollController();
  final GlobalKey _loadingPlaceholderKey = GlobalKey();

  final GlobalKey _tutorialFreeTalkKey = GlobalKey();
  final GlobalKey _tutorialContinueKey = GlobalKey();
  final GlobalKey _tutorialRecommendedKey = GlobalKey();
  final GlobalKey _tutorialArticlesKey = GlobalKey();
  OverlayEntry? _tutorialOverlayEntry;
  int _tutorialStep = 0;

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

  @override
  void dispose() {
    _removeTutorialOverlay();
    _hubScroll.dispose();
    _catalogScroll.dispose();
    super.dispose();
  }

  /// Scrolls the visible Talks list (hub or See all catalog) to the top.
  void scrollToTop() {
    final controller =
        _seeAll == _TalksSeeAll.none ? _hubScroll : _catalogScroll;
    if (!controller.hasClients) return;
    controller.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  void _mutateHubState(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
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
      return;
    }
    if (!_articlesLoading) {
      setState(() => _articlesLoading = true);
    }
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

  void _openRolePlayCatalog() =>
      setState(() => _seeAll = _TalksSeeAll.rolePlay);

  void _openArticlesCatalog() =>
      setState(() => _seeAll = _TalksSeeAll.articles);

  void _closeSeeAll() {
    if (_seeAll == _TalksSeeAll.none) return;
    setState(() => _seeAll = _TalksSeeAll.none);
  }

  Future<void> _openHistoryDrawer() {
    return showTalksHistoryDrawer(
      context: context,
      conversations: widget.conversations,
      now: widget.now,
      onSelect: widget.onOpenConversation,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(child: _buildForYou()),
        if (_seeAll != _TalksSeeAll.none)
          Positioned.fill(child: _buildSeeAll(_seeAll)),
      ],
    );
  }

  Widget _hubHeader({
    required bool showTips,
    required bool showDismiss,
    VoidCallback? onDismiss,
    String? title,
    IconData? icon,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: ChatTitleBar(
        showDismiss: showDismiss,
        onDismiss: onDismiss,
        onTipsPressed: showTips ? _startTalksTutorial : null,
        tipsTooltip: l10n.talksHowToUseTalks,
        title: title,
        icon: icon,
      ),
    );
  }

  /// Communication track, directly under the title bar.
  ///
  /// Top inset tops up the title bar's bottom padding to the same 12 Cards and
  /// Course leave above their track. No bottom pad — the greeting owns the gap.
  Widget _trackSection() {
    final track = widget.trackSection;
    if (track == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
      child: track,
    );
  }

  Widget _hubGreeting() {
    final l10n = AppLocalizations.of(context)!;
    final code = widget.learningLanguageCode?.trim().toLowerCase();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: HubGreeting(
        languageCode: code,
        subtitle: talksHubIntroSubtitle(l10n, widget.languageName),
      ),
    );
  }

  Widget _buildForYou() {
    final l10n = AppLocalizations.of(context)!;
    final hubLoading = widget.listLoading || _articlesLoading;
    if (hubLoading) {
      return ListView(
        key: const ValueKey<String>('talks-hub-list'),
        controller: _hubScroll,
        children: [
          _hubHeader(showTips: true, showDismiss: false),
          _trackSection(),
          _hubGreeting(),
          TalksLoadingPlaceholder(key: _loadingPlaceholderKey),
        ],
      );
    }
    final recommended = kTalkTopics.take(kTalksRecommendedCount).toList();
    return ListView(
      key: const ValueKey<String>('talks-hub-list'),
      controller: _hubScroll,
      children: [
        _hubHeader(showTips: true, showDismiss: false),
        _trackSection(),
        _hubGreeting(),
        TalksFreeTalkCard(
          key: _tutorialFreeTalkKey,
          languageName: widget.languageName,
          topicController: widget.topicController,
          topicFocus: widget.topicFocus,
          modality: widget.modality,
          onModalityChanged: widget.onModalityChanged,
          recording: widget.recording,
          sending: widget.sending,
          nothingRecorded: widget.nothingRecorded,
          onMic: widget.onMic,
          onSendTopic: widget.onSendTopic,
          onSurpriseMe: widget.onSurpriseMe,
          enabled: widget.enabled,
        ),
        if (widget.conversations.isNotEmpty)
          KeyedSubtree(
            key: _tutorialContinueKey,
            child: TalksContinueCard(
              conversation: widget.conversations.first,
              onContinue: widget.onContinue,
              onHistory: () {
                unawaited(_openHistoryDrawer());
              },
              now: widget.now,
              enabled: widget.enabled,
            ),
          ),
        KeyedSubtree(
          key: _tutorialRecommendedKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.talksRecommended,
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.enabled ? _openRolePlayCatalog : null,
                      child: Text(l10n.talksSeeAll),
                    ),
                  ],
                ),
              ),
              TalksTopicCarousel(
                topics: recommended,
                onSelect: widget.onSelectTopic,
                enabled: widget.enabled,
              ),
            ],
          ),
        ),
        KeyedSubtree(
          key: _tutorialArticlesKey,
          child: TalksArticlesSection(
            articles: _articles,
            loading: _articlesLoading,
            onSelect: widget.onSelectArticle,
            onAiPick: _onAiPick,
            onSeeAll: _openArticlesCatalog,
            enabled: widget.enabled,
            limit: 6,
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildSeeAll(_TalksSeeAll kind) {
    final l10n = AppLocalizations.of(context)!;
    final isRolePlay = kind == _TalksSeeAll.rolePlay;
    return talksThreadDismissScope(
      enabled: true,
      onDismiss: _closeSeeAll,
      child: Material(
        key: ValueKey<String>(
          isRolePlay ? 'talks-role-play-catalog' : 'talks-articles-catalog',
        ),
        color: Theme.of(context).colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _hubHeader(
              showTips: false,
              showDismiss: true,
              onDismiss: _closeSeeAll,
              title: isRolePlay
                  ? l10n.talksCategoryRolePlay
                  : l10n.talksArticlesYouRead,
              icon: isRolePlay
                  ? Icons.theater_comedy_outlined
                  : Icons.article_outlined,
            ),
            Expanded(
              child: TalksCatalogPage(
                kind: isRolePlay
                    ? TalksCatalogKind.rolePlay
                    : TalksCatalogKind.articles,
                articles: _articles,
                articlesLoading: _articlesLoading,
                onSelectTopic: widget.onSelectTopic,
                onSelectArticle: widget.onSelectArticle,
                enabled: widget.enabled,
                scrollController: _catalogScroll,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
