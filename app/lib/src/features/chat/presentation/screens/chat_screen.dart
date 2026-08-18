import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:archipelago/src/features/chat/data/chat_recording_quality.dart';
import 'package:archipelago/src/features/chat/domain/chat_opener.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_action_buttons.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_message_bubble.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_pulse_bubble.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.isCurrentTab,
  });

  final bool isCurrentTab;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatController _controller;
  final TextEditingController _composer = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final AudioRecorder _recorder = AudioRecorder();
  DateTime? _recordingStartedAt;
  String? _boundLanguage;
  bool _pendingFocus = false;
  int _scrollSignature = 0;
  double _keyboardInset = 0;
  bool _nothingRecorded = false;
  Timer? _nothingRecordedTimer;

  @override
  void initState() {
    super.initState();
    _controller = ChatController()..addListener(_onControllerTick);
    _composerFocus.addListener(_onComposerFocus);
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

  void _scrollToEnd({bool instant = false}) {
    void run() {
      if (!mounted || !_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (instant) {
        _scroll.jumpTo(target);
        return;
      }
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }

    if (instant && _scroll.hasClients) {
      run();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => run());
  }

  void _dismissKeyboard() {
    _pendingFocus = false;
    _composerFocus.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _onComposerFocus() {
    if (!_composerFocus.hasFocus) return;
    _scrollToEnd(instant: true);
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
    _controller.removeListener(_onControllerTick);
    _composerFocus.removeListener(_onComposerFocus);
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    _nothingRecordedTimer?.cancel();
    _controller.dispose();
    _recorder.dispose();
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
      Amplitude? amplitude;
      try {
        amplitude = await _recorder.getAmplitude();
      } catch (_) {}
      final path = await _recorder.stop();
      _recordingStartedAt = null;
      _controller.setRecording(false);
      final bytes = path == null ? <int>[] : await XFile(path).readAsBytes();
      if (!chatClipHasSpeech(
        byteCount: bytes.length,
        duration: elapsed,
        peakDb: amplitude?.max,
      )) {
        _showNothingRecorded();
        return;
      }
      final outcome = await _controller.sendAudio(bytes);
      if (outcome == SendAudioOutcome.empty) {
        _showNothingRecorded();
      }
      return;
    }
    _hideNothingRecorded();
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.chatMicUnavailable)),
      );
      return;
    }
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.chatMicDenied)),
        );
      }
      return;
    }
    if (!await _recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.chatMicDenied)),
        );
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/talivo_chat_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path,
    );
    _recordingStartedAt = DateTime.now();
    _controller.setRecording(true);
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

  Future<void> _onWrite() async {
    _pendingFocus = true;
    if (_controller.active == null) {
      await _controller.startConversation(ChatReplyModality.text);
    } else {
      _controller.setShowComposer(true);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _composerFocus.requestFocus();
      _scrollToEnd(instant: true);
    });
  }

  Future<void> _onSpeakStart() async {
    _pendingFocus = false;
    _composerFocus.unfocus();
    final userFirst = _controller.selectedOpener == ChatOpener.userFirst;
    await _controller.startConversation(ChatReplyModality.voice);
    if (!mounted || _controller.active == null || !userFirst) return;
    if (!_controller.recording && !_controller.sending) {
      await _toggleRecording();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
        if (keyboardInset > _keyboardInset) {
          _scrollToEnd(instant: true);
        }
        _keyboardInset = keyboardInset;
        final languageMissing =
            _boundLanguage == null || _boundLanguage!.isEmpty;
        final rawTitle = _controller.active?.title?.trim().isNotEmpty == true
            ? _controller.active!.title!
            : l10n.navChat;
        final level = _controller.active?.cefrLevel;
        final title =
            (level != null && level.isNotEmpty && _controller.active != null)
                ? '$level  ·  $rawTitle'
                : rawTitle;
        final showThread = _controller.active != null || _controller.starting;
        final showReplyBar =
            !languageMissing && (showThread || _controller.showComposer);
        return Column(
          children: [
            Listener(
              onPointerDown: (_) => _dismissKeyboard(),
              child: ChatTitleBar(
                title: title,
                conversations: _controller.conversations,
                activeId: _controller.active?.id,
                visible: widget.isCurrentTab,
                onNew: _controller.closeActive,
                onSelect: _controller.openConversation,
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
              child: Stack(
                children: [
                  Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (_) => _dismissKeyboard(),
                    child: _buildBody(l10n, languageMissing, showThread),
                  ),
                  if (showReplyBar && _controller.active != null)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: ChatReplyBar(
                        showComposer: _controller.showComposer,
                        recording: _controller.recording,
                        sending: _controller.sending,
                        nothingRecorded: _nothingRecorded,
                        controller: _composer,
                        focusNode: _composerFocus,
                        onMic: _toggleRecording,
                        onWrite: _onWrite,
                        onSend: () {
                          final text = _composer.text;
                          _composer.clear();
                          _controller.sendText(text);
                        },
                      ),
                    )
                  else if (showReplyBar &&
                      _controller.starting &&
                      _controller.showComposer)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: ChatReplyBar(
                        showComposer: true,
                        recording: false,
                        sending: true,
                        controller: _composer,
                        focusNode: _composerFocus,
                        onMic: () {},
                        onWrite: () {},
                        onSend: () {},
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBody(
    AppLocalizations l10n,
    bool languageMissing,
    bool showThread,
  ) {
    if (languageMissing) {
      return Center(child: Text(l10n.chatPickLanguage));
    }
    if (!showThread) {
      return ChatInitiateButtons(
        enabled: !_controller.sending,
        selectedCefr: _controller.selectedCefr,
        onCefrChanged: _controller.setSelectedCefr,
        selectedOpener: _controller.selectedOpener,
        onOpenerChanged: _controller.setSelectedOpener,
        onSpeak: _onSpeakStart,
        onWrite: _onWrite,
      );
    }
    final messages = _controller.active?.messages ?? const [];
    final waitingForAgent = _controller.awaitingReply ||
        (_controller.starting &&
            _controller.selectedOpener == ChatOpener.agentTopic);
    final extra = (_controller.transcribing ? 1 : 0) +
        (waitingForAgent ? 1 : 0) +
        (_controller.loadingConversation && messages.isEmpty ? 2 : 0);
    final showOverlay =
        !languageMissing && (showThread || _controller.showComposer);
    return ListView.builder(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        0,
        8,
        0,
        showOverlay
            ? ChatReplyBar.scrollClearance(
                context,
                nothingRecorded: _nothingRecorded,
              )
            : 20,
      ),
      itemCount: messages.length + extra,
      itemBuilder: (context, index) {
        if (index < messages.length) {
          final message = messages[index];
          return ChatMessageBubble(
            message: message,
            isPlaying: _controller.audio.isPlaying(message.id),
            onPlay:
                message.isUser ? null : () => _controller.playMessage(message),
          );
        }
        final placeholderIndex = index - messages.length;
        if (_controller.transcribing && placeholderIndex == 0) {
          return const ChatPulseBubble(isUser: true);
        }
        return const ChatPulseBubble(isUser: false);
      },
    );
  }
}
