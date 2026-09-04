part of 'chat_screen.dart';

extension ChatScreenTalks on ChatScreenState {
  void _syncTalksCefrFromProgress() {
    if (!mounted) return;
    final progress = context.read<CefrProgressProvider>().progress;
    _controller.setSelectedCefr(talksCefrFromCommunicationProgress(progress));
  }

  Future<void> _syncLanguage({bool force = false}) async {
    final auth = context.read<AuthProvider>();
    if (auth.isInitializing) return;
    final user = auth.currentUser;
    final language = user?.langLearning?.trim();
    _syncTalksCefrFromProgress();
    if (!force && language == _boundLanguage) {
      if (mounted) _mutateChatScreenState(() => _talksHubReady = true);
      return;
    }
    _boundLanguage = language;
    await _controller.setLanguage(language);
    if (mounted) {
      _syncTalksCefrFromProgress();
      _mutateChatScreenState(() => _talksHubReady = true);
    }
  }

  String _talksCefrLevel() {
    final progress = context.read<CefrProgressProvider>().progress;
    final level = talksCefrFromCommunicationProgress(progress);
    _controller.setSelectedCefr(level);
    return level;
  }

  Future<void> _onSurpriseMe() async {
    _pendingFocus = false;
    _topicFocus.unfocus();
    _composerFocus.unfocus();
    await _controller.startConversation(
      _controller.replyModality,
      opener: ChatOpener.agentTopic,
      cefrLevel: _talksCefrLevel(),
    );
  }

  Future<void> _onSendHubTopic() async {
    final topic = _topic.text.trim();
    if (topic.isEmpty || _controller.sending) return;
    _topic.clear();
    _topicFocus.unfocus();
    await _controller.startConversation(
      ChatReplyModality.text,
      opener: ChatOpener.agentTopic,
      topic: topic,
      cefrLevel: _talksCefrLevel(),
    );
  }

  Future<void> _onHubMic() async {
    if (_controller.recording) {
      await _toggleRecording();
      return;
    }
    final topic = _topic.text.trim();
    if (topic.isNotEmpty) {
      _topic.clear();
      _topicFocus.unfocus();
      await _controller.startConversation(
        _controller.replyModality,
        opener: ChatOpener.agentTopic,
        topic: topic,
        cefrLevel: _talksCefrLevel(),
      );
      return;
    }
    _talksCefrLevel();
    await _toggleRecording();
  }

  Future<void> _onSelectTopic(TalkTopic topic) async {
    final l10n = AppLocalizations.of(context)!;
    _topicFocus.unfocus();
    await _controller.startConversation(
      _controller.replyModality,
      opener: ChatOpener.agentTopic,
      topic: topic.title(l10n),
      context: topic.kickoff,
      cefrLevel: _talksCefrLevel(),
    );
  }

  Future<void> _onSelectArticle(GrammarCatalogFeature article) async {
    _topicFocus.unfocus();
    await _controller.startConversation(
      _controller.replyModality,
      opener: ChatOpener.agentTopic,
      topic: article.displayTitle,
      context: talkArticleKickoffContext(article),
      cefrLevel: _talksCefrLevel(),
    );
  }
}
