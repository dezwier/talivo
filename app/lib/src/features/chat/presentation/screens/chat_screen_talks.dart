part of 'chat_screen.dart';

extension ChatScreenTalks on ChatScreenState {
  bool _blockIfComingSoon() {
    if (context.read<AuthProvider>().currentUser?.isAdmin == true) {
      return false;
    }
    _topicFocus.unfocus();
    _composerFocus.unfocus();
    if (!_comingSoonOpen) {
      _mutateChatScreenState(() => _comingSoonOpen = true);
    }
    return true;
  }

  void _closeComingSoon() {
    if (!_comingSoonOpen) return;
    _mutateChatScreenState(() => _comingSoonOpen = false);
  }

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
    final isAdmin = user?.isAdmin == true;
    _syncTalksCefrFromProgress();
    if (!force && language == _boundLanguage && isAdmin == _boundAsAdmin) {
      if (mounted) _mutateChatScreenState(() => _talksHubReady = true);
      return;
    }
    _boundLanguage = language;
    _boundAsAdmin = isAdmin;
    if (isAdmin) {
      await _controller.setLanguage(language);
    } else {
      // Non-admins never list or start conversations, so skip those endpoints.
      await _controller.setLanguage(null);
    }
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
    if (_blockIfComingSoon()) return;
    _pendingFocus = false;
    _topicFocus.unfocus();
    _composerFocus.unfocus();
    await _controller.startConversation(
      opener: ChatOpener.agentTopic,
      cefrLevel: _talksCefrLevel(),
    );
  }

  Future<void> _onSendHubTopic() async {
    if (_blockIfComingSoon()) return;
    final text = _topic.text.trim();
    if (text.isEmpty || _controller.sending) return;
    _topic.clear();
    _topicFocus.unfocus();
    _talksCefrLevel();
    await _controller.sendText(text);
    if (mounted) {
      context.read<CefrProgressProvider>().refresh();
    }
  }

  Future<void> _onHubMic() async {
    if (_controller.recording) {
      await _toggleRecording();
      return;
    }
    if (_blockIfComingSoon()) return;
    _talksCefrLevel();
    await _toggleRecording();
  }

  Future<void> _onSelectTopic(TalkTopic topic) async {
    if (_blockIfComingSoon()) return;
    final l10n = AppLocalizations.of(context)!;
    _topicFocus.unfocus();
    await _controller.startConversation(
      opener: ChatOpener.agentTopic,
      topic: topic.title(l10n),
      context: topic.kickoff,
      cefrLevel: _talksCefrLevel(),
    );
  }

  Future<void> _onSelectArticle(GrammarCatalogFeature article) async {
    if (_blockIfComingSoon()) return;
    _topicFocus.unfocus();
    await _controller.startConversation(
      opener: ChatOpener.agentTopic,
      topic: article.displayTitle,
      context: talkArticleKickoffContext(article),
      cefrLevel: _talksCefrLevel(),
    );
  }
}
