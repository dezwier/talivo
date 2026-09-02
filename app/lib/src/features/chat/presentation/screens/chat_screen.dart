import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:archipelago/src/features/chat/data/chat_interactive_keyboard.dart';
import 'package:archipelago/src/features/chat/data/chat_recording_quality.dart';
import 'package:archipelago/src/features/chat/domain/chat_opener.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_action_buttons.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_message_bubble.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_pulse_bubble.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_hub.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_thread_dismiss_swipe.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

part 'chat_thread_scroll.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.isCurrentTab,
  });

  final bool isCurrentTab;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  late final ChatController _controller;
  final TextEditingController _composer = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final TextEditingController _topic = TextEditingController();
  final FocusNode _topicFocus = FocusNode();
  final _ChatThreadScrollController _scroll = _ChatThreadScrollController();
  final AudioRecorder _recorder = AudioRecorder();
  DateTime? _recordingStartedAt;
  String _recordingFilename = 'speech.m4a';
  String? _boundLanguage;
  bool _pendingFocus = false;
  int _scrollSignature = 0;
  double _keyboardInset = 0;
  bool _nothingRecorded = false;
  Timer? _nothingRecordedTimer;
  Timer? _amplitudeTimer;
  Timer? _keyboardSettleTimer;
  double? _recordingPeakDb;
  bool _pinnedToLatest = true;
  bool _draggingKeyboard = false;
  bool _interactiveKeyboardActive = false;
  double _lastKeyboardInset = 0;
  double _keyboardDragDy = 0;
  double _dragGrabTop = 0;
  double _dragRestingInset = 0;
  int? _keyboardPointerId;
  void Function(PointerEvent)? _keyboardPointerRoute;
  ScrollHoldController? _scrollHold;
  double _heldScrollPixels = 0;
  final GlobalKey _replyBarKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = ChatController()..addListener(_onControllerTick);
    _scroll.addListener(_onScrollPosition);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.isCurrentTab) {
      _syncLanguage();
    }
  }

  @override
  void didUpdateWidget(ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) {
      _syncLanguage(force: true);
    } else if (!widget.isCurrentTab && oldWidget.isCurrentTab) {
      _dismissKeyboard();
    }
  }

  void _onControllerTick() {
    final signature = Object.hash(
      _controller.active?.id,
      _controller.active?.messages.length,
      _controller.transcribing,
      _controller.awaitingReply,
      _controller.starting,
    );
    if (signature != _scrollSignature) {
      _scrollSignature = signature;
      _scrollToEnd();
    }
    if (_pendingFocus && _controller.showComposer) {
      _pendingFocus = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _composerFocus.requestFocus();
      });
    }
  }

  void _onScrollPosition() {
    if (!_scroll.hasClients || _draggingKeyboard || _scroll.pinToMinExtent) {
      return;
    }
    final position = _scroll.position;
    _pinnedToLatest = position.pixels <= position.minScrollExtent + 32;
  }

  void _scrollToEnd({bool instant = false}) {
    if (_scroll.pinToMinExtent) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final target = position.minScrollExtent;
      if ((target - position.pixels).abs() < 1) return;
      if (instant) {
        position.jumpTo(target);
        return;
      }
      position.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  double _rawKeyboardInset() {
    final view = View.of(context);
    return view.viewInsets.bottom / view.devicePixelRatio;
  }

  @override
  void didChangeMetrics() {
    if (!mounted || !widget.isCurrentTab) return;
    _noteKeyboardInset(_rawKeyboardInset());
  }

  void _noteKeyboardInset(double inset) {
    final delta = (inset - _keyboardInset).abs();
    _keyboardInset = inset;
    if (inset > 8) _lastKeyboardInset = inset;
    if (_draggingKeyboard) return;
    if (delta > 0.5 && _pinnedToLatest) {
      _scroll.pinToMinExtent = true;
      _keyboardSettleTimer?.cancel();
      _keyboardSettleTimer = Timer(const Duration(milliseconds: 48), () {
        if (!mounted || _draggingKeyboard) return;
        _scroll.pinToMinExtent = false;
      });
    }
    if (inset > 8) {
      final override = chatKeyboardInsetOverride.value;
      if (override != null && override > 8) {
        setChatKeyboardInsetOverride(null);
      }
      return;
    }
    _keyboardSettleTimer?.cancel();
    _scroll.pinToMinExtent = false;
    if (chatKeyboardInsetOverride.value != null) {
      setChatKeyboardInsetOverride(null);
    }
  }

  double _composerGrabTop(double screenHeight, double restingInset) {
    final box = _replyBarKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize && box.attached) {
      return box.localToGlobal(Offset.zero).dy;
    }
    return screenHeight -
        restingInset -
        ChatReplyBar.fieldHeight -
        ChatReplyBar.verticalPadding;
  }

  void _attachKeyboardPointerRoute(int pointer) {
    if (_keyboardPointerRoute != null) return;
    _keyboardPointerId = pointer;
    _keyboardPointerRoute = (PointerEvent event) {
      if (event.pointer != _keyboardPointerId) return;
      if (event is PointerMoveEvent) {
        _continueKeyboardDrag(event);
        return;
      }
      if (event is PointerUpEvent || event is PointerCancelEvent) {
        _endKeyboardDrag(event.position.dy);
      }
    };
    GestureBinding.instance.pointerRouter
        .addGlobalRoute(_keyboardPointerRoute!);
  }

  void _detachKeyboardPointerRoute() {
    final route = _keyboardPointerRoute;
    if (route == null) return;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(route);
    _keyboardPointerRoute = null;
    _keyboardPointerId = null;
  }

  void _onThreadPointerMove(PointerMoveEvent event) {
    if (_keyboardPointerId != null) return;
    if (!widget.isCurrentTab) return;
    if (_keyboardInset <= 8) return;
    if (event.delta.dy <= 0) return;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final grabTop = _composerGrabTop(screenHeight, _keyboardInset);
    if (event.position.dy < grabTop) return;
    _draggingKeyboard = true;
    _interactiveKeyboardActive = chatSupportsInteractiveKeyboard;
    _keyboardDragDy = event.delta.dy;
    _dragGrabTop = grabTop;
    _dragRestingInset = _keyboardInset;
    _holdScroll();
    _attachKeyboardPointerRoute(event.pointer);
    if (chatSupportsInteractiveKeyboard) {
      setChatKeyboardInsetOverride(_keyboardInset);
    }
    _continueKeyboardDrag(event);
  }

  void _continueKeyboardDrag(PointerMoveEvent event) {
    if (!_draggingKeyboard) return;
    _keyboardDragDy = event.delta.dy;
    _lockHeldScroll();
    final screenHeight = MediaQuery.sizeOf(context).height;
    if (chatSupportsInteractiveKeyboard) {
      reportChatInteractiveKeyboardMove(
        chatInteractiveKeyboardPointerY(
          pointerY: event.position.dy,
          screenHeight: screenHeight,
          restingInset: _dragRestingInset,
          grabTop: _dragGrabTop,
        ),
      );
      setChatKeyboardInsetOverride(
        chatDraggedKeyboardInset(
          pointerY: event.position.dy,
          screenHeight: screenHeight,
          restingInset: _dragRestingInset,
          grabTop: _dragGrabTop,
        ),
      );
    }
  }

  void _endKeyboardDrag(double pointerY, {bool forceDismiss = false}) {
    if (!_draggingKeyboard && !_interactiveKeyboardActive) return;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final inset = chatDraggedKeyboardInset(
      pointerY: pointerY,
      screenHeight: screenHeight,
      restingInset: _dragRestingInset,
      grabTop: _dragGrabTop,
    );
    final dismissing = forceDismiss ||
        chatShouldDismissInteractiveKeyboard(
          lastDeltaY: _keyboardDragDy,
          inset: inset,
          restingInset: _dragRestingInset,
        );
    if (_interactiveKeyboardActive) {
      finishChatInteractiveKeyboard(
        dismiss: dismissing,
        pointerY: pointerY,
        screenHeight: screenHeight,
        restingInset: _dragRestingInset,
        grabTop: _dragGrabTop,
      );
    }
    _draggingKeyboard = false;
    _interactiveKeyboardActive = false;
    _releaseScroll();
    _detachKeyboardPointerRoute();
    if (!chatSupportsInteractiveKeyboard) {
      _pendingFocus = false;
      _composerFocus.unfocus();
      FocusManager.instance.primaryFocus?.unfocus();
      return;
    }
    setChatKeyboardInsetOverride(dismissing ? 0 : _lastKeyboardInset);
    if (dismissing) {
      _pendingFocus = false;
      Future<void>.delayed(const Duration(milliseconds: 320), () {
        if (!mounted || _draggingKeyboard) return;
        _composerFocus.unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
        setChatKeyboardInsetOverride(null);
      });
      return;
    }
    _pendingFocus = false;
    if (!_composerFocus.hasFocus) {
      _composerFocus.requestFocus();
    }
    showChatSoftwareKeyboard();
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (!mounted || _draggingKeyboard) return;
      if (_rawKeyboardInset() > 8) return;
      if (!_composerFocus.hasFocus) {
        _composerFocus.requestFocus();
      }
      showChatSoftwareKeyboard();
    });
  }

  void _holdScroll() {
    if (!_scroll.hasClients) return;
    _releaseScroll();
    _heldScrollPixels = _scroll.position.pixels;
    try {
      _scrollHold = _scroll.position.hold(() {});
    } catch (_) {}
  }

  void _lockHeldScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if ((position.pixels - _heldScrollPixels).abs() < 0.5) return;
    position.jumpTo(
      _heldScrollPixels.clamp(
          position.minScrollExtent, position.maxScrollExtent),
    );
  }

  void _releaseScroll() {
    _scrollHold?.cancel();
    _scrollHold = null;
  }

  void _onThreadPointerUp(PointerEvent event) {
    _endKeyboardDrag(event.position.dy);
  }

  Future<void> _dismissThread() async {
    _dismissKeyboard();
    _composer.clear();
    if (_controller.recording) {
      _stopAmplitudeSampling();
      _recordingPeakDb = null;
      try {
        await _recorder.stop();
      } catch (_) {}
      _recordingStartedAt = null;
      _controller.setRecording(false);
    }
    _controller.closeActive();
  }

  void _dismissKeyboard() {
    if (_draggingKeyboard || _interactiveKeyboardActive) return;
    _pendingFocus = false;
    if (_pinnedToLatest && _keyboardInset > 8) {
      _scroll.pinToMinExtent = true;
    }
    _composerFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _syncLanguage({bool force = false}) async {
    final language =
        context.watch<AuthProvider>().currentUser?.langLearning?.trim();
    if (!force && language == _boundLanguage) return;
    _boundLanguage = language;
    await _controller.setLanguage(language);
  }

  @override
  void dispose() {
    if (_interactiveKeyboardActive) {
      finishChatInteractiveKeyboard(
        dismiss: true,
        pointerY: 4000,
        screenHeight: 4000,
        restingInset: _dragRestingInset,
        grabTop: _dragGrabTop,
      );
    }
    _detachKeyboardPointerRoute();
    _releaseScroll();
    setChatKeyboardInsetOverride(null);
    _controller.removeListener(_onControllerTick);
    _composer.dispose();
    _composerFocus.dispose();
    _topic.dispose();
    _topicFocus.dispose();
    _scroll.dispose();
    _nothingRecordedTimer?.cancel();
    _keyboardSettleTimer?.cancel();
    _stopAmplitudeSampling();
    _controller.dispose();
    _recorder.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    final l10n = AppLocalizations.of(context)!;
    _pendingFocus = false;
    _composerFocus.unfocus();
    if (_controller.recording) {
      final elapsed = _recordingStartedAt == null
          ? Duration.zero
          : DateTime.now().difference(_recordingStartedAt!);
      _stopAmplitudeSampling();
      await _sampleAmplitude();
      final peakDb = _recordingPeakDb;
      _recordingPeakDb = null;
      final path = await _recorder.stop();
      _recordingStartedAt = null;
      _controller.setRecording(false);
      final bytes = path == null ? <int>[] : await XFile(path).readAsBytes();
      if (!chatClipHasSpeech(
        byteCount: bytes.length,
        duration: elapsed,
        peakDb: peakDb,
      )) {
        _showNothingRecorded();
        return;
      }
      final outcome = await _controller.sendAudio(
        bytes,
        filename: _recordingFilename,
      );
      if (outcome == SendAudioOutcome.empty) {
        _showNothingRecorded();
      }
      return;
    }
    _hideNothingRecorded();
    if (!kIsWeb) {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        _showMicDenied(l10n);
        return;
      }
    }
    try {
      if (!await _recorder.hasPermission()) {
        _showMicDenied(l10n);
        return;
      }
    } catch (_) {
      _showMicDenied(l10n);
      return;
    }
    const encoder = kIsWeb ? AudioEncoder.wav : AudioEncoder.aacLc;
    if (!await _recorder.isEncoderSupported(encoder)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.chatMicUnavailable)),
        );
      }
      return;
    }
    _recordingFilename = kIsWeb ? 'speech.wav' : 'speech.m4a';
    final path = kIsWeb
        ? ''
        : '${(await getTemporaryDirectory()).path}/talivo_chat_${DateTime.now().millisecondsSinceEpoch}.m4a';
    try {
      await _recorder.start(
        const RecordConfig(encoder: encoder, numChannels: 1),
        path: path,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.chatMicUnavailable)),
        );
      }
      return;
    }
    _recordingStartedAt = DateTime.now();
    _controller.setRecording(true);
    _startAmplitudeSampling();
  }

  void _showMicDenied(AppLocalizations l10n) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.chatMicDenied)),
    );
  }

  void _startAmplitudeSampling() {
    _stopAmplitudeSampling();
    _recordingPeakDb = null;
    _amplitudeTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      unawaited(_sampleAmplitude());
    });
    unawaited(_sampleAmplitude());
  }

  void _stopAmplitudeSampling() {
    _amplitudeTimer?.cancel();
    _amplitudeTimer = null;
  }

  Future<void> _sampleAmplitude() async {
    try {
      final amplitude = await _recorder.getAmplitude();
      _recordingPeakDb = mergeRecordingPeakDb(_recordingPeakDb, amplitude.max);
      _recordingPeakDb =
          mergeRecordingPeakDb(_recordingPeakDb, amplitude.current);
    } catch (_) {}
  }

  void _showNothingRecorded() {
    _nothingRecordedTimer?.cancel();
    if (!mounted) return;
    setState(() => _nothingRecorded = true);
    _nothingRecordedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _nothingRecorded = false);
    });
  }

  void _hideNothingRecorded() {
    _nothingRecordedTimer?.cancel();
    if (!_nothingRecorded || !mounted) return;
    setState(() => _nothingRecorded = false);
  }

  Future<void> _onSurpriseMe() async {
    _pendingFocus = false;
    _topicFocus.unfocus();
    _composerFocus.unfocus();
    await _controller.startConversation(
      _controller.replyModality,
      opener: ChatOpener.agentTopic,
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
      );
      return;
    }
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
    );
  }

  Future<void> _onSelectArticle(GrammarCatalogFeature article) async {
    _topicFocus.unfocus();
    await _controller.startConversation(
      _controller.replyModality,
      opener: ChatOpener.agentTopic,
      topic: article.displayTitle,
      context: talkArticleKickoffContext(article),
    );
  }

  String? _learningLanguageName(BuildContext context) {
    final code = _boundLanguage;
    if (code == null || code.isEmpty) return null;
    final languages = context.watch<LanguagesProvider>().languages;
    Language? match;
    for (final language in languages) {
      if (language.code == code.toLowerCase()) {
        match = language;
        break;
      }
    }
    if (match == null) return code;
    return getLanguageDisplayName(context, match);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final languageMissing =
            _boundLanguage == null || _boundLanguage!.isEmpty;
        final showThread = _controller.active != null || _controller.starting;
        final showReplyBar = !languageMissing && showThread;
        final user = context.watch<AuthProvider>().currentUser;
        return talksThreadDismissScope(
          enabled: showThread,
          onDismiss: () {
            unawaited(_dismissThread());
          },
          child: Column(
            children: [
              if (showThread)
                Listener(
                  onPointerDown: (_) => _dismissKeyboard(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: ChatTitleBar(
                      conversations: _controller.conversations,
                      activeId: _controller.active?.id,
                      visible: widget.isCurrentTab,
                      showHistory: false,
                      showDismiss: true,
                      onDismiss: () {
                        unawaited(_dismissThread());
                      },
                      onSelect: _controller.openConversation,
                    ),
                  ),
                ),
              if (_controller.errorMessage != null)
                Listener(
                  onPointerDown: (_) => _dismissKeyboard(),
                  child: Material(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _controller.errorMessage!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Listener(
                  onPointerMove: _onThreadPointerMove,
                  onPointerUp: _onThreadPointerUp,
                  onPointerCancel: _onThreadPointerUp,
                  child: Stack(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _dismissKeyboard,
                        child: _buildBody(
                          l10n,
                          languageMissing,
                          showThread,
                          user?.langNative,
                        ),
                      ),
                      if (showReplyBar)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: ChatReplyBar(
                            key: _replyBarKey,
                            recording: _controller.recording,
                            sending: _controller.sending,
                            nothingRecorded: _nothingRecorded,
                            controller: _composer,
                            focusNode: _composerFocus,
                            onMic: _toggleRecording,
                            onSend: () {
                              final text = _composer.text;
                              _composer.clear();
                              _controller.sendText(text);
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(
    AppLocalizations l10n,
    bool languageMissing,
    bool showThread,
    String? nativeLanguageCode,
  ) {
    if (languageMissing) {
      return Center(child: Text(l10n.chatPickLanguage));
    }
    if (!showThread) {
      return TalksHub(
        languageName: _learningLanguageName(context),
        learningLanguageCode: _boundLanguage,
        nativeLanguageCode: nativeLanguageCode,
        conversations: _controller.conversations,
        selectedCefr: _controller.selectedCefr,
        onCefrChanged: _controller.setSelectedCefr,
        modality: _controller.replyModality,
        onModalityChanged: _controller.setReplyModality,
        topicController: _topic,
        topicFocus: _topicFocus,
        recording: _controller.recording,
        sending: _controller.sending,
        nothingRecorded: _nothingRecorded,
        onMic: _onHubMic,
        onSendTopic: _onSendHubTopic,
        onSurpriseMe: _onSurpriseMe,
        onSelectTopic: _onSelectTopic,
        onSelectArticle: _onSelectArticle,
        onContinue: () {
          final items = _controller.conversations;
          if (items.isNotEmpty) _controller.openConversation(items.first.id);
        },
        onOpenConversation: _controller.openConversation,
        enabled: !_controller.sending && !_controller.recording,
      );
    }
    final messages = _controller.active?.messages ?? const [];
    final waitingForAgent = _controller.awaitingReply ||
        (_controller.starting &&
            _controller.selectedOpener == ChatOpener.agentTopic);
    final extra = (_controller.transcribing ? 1 : 0) +
        (waitingForAgent ? 1 : 0) +
        (_controller.loadingConversation && messages.isEmpty ? 2 : 0);
    final showOverlay = !languageMissing;
    final itemCount = messages.length + extra;
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      physics: const _ChatThreadScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      padding: EdgeInsets.fromLTRB(
        0,
        8,
        0,
        showOverlay ? ChatReplyBar.scrollClearance(context) : 20,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        final visualIndex = itemCount - 1 - index;
        if (visualIndex < messages.length) {
          final message = messages[visualIndex];
          return ChatMessageBubble(
            message: message,
            isPlaying: _controller.audio.isPlaying(message.id),
            onPlay:
                message.isUser ? null : () => _controller.playMessage(message),
          );
        }
        final placeholderIndex = visualIndex - messages.length;
        if (_controller.transcribing && placeholderIndex == 0) {
          return const ChatPulseBubble(isUser: true);
        }
        return const ChatPulseBubble(isUser: false);
      },
    );
  }
}
