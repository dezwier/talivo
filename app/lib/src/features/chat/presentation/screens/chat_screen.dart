import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:archipelago/src/features/chat/data/chat_recording_quality.dart';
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

  @override
  void initState() {
    super.initState();
    _controller = ChatController()..addListener(_onControllerTick);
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

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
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
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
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
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.chatNothingRecorded)),
    );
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
    });
  }

  Future<void> _onSpeakStart() async {
    _pendingFocus = false;
    _composerFocus.unfocus();
    await _controller.startConversation(ChatReplyModality.voice);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final languageMissing =
            _boundLanguage == null || _boundLanguage!.isEmpty;
        final title = _controller.active?.title?.trim().isNotEmpty == true
            ? _controller.active!.title!
            : l10n.navChat;
        final showThread = _controller.active != null || _controller.starting;
        final showReplyBar =
            !languageMissing && (showThread || _controller.showComposer);
        return Column(
          children: [
            ChatTitleBar(
              title: title,
              conversations: _controller.conversations,
              activeId: _controller.active?.id,
              visible: widget.isCurrentTab,
              onNew: _controller.closeActive,
              onSelect: _controller.openConversation,
            ),
            if (_controller.errorMessage != null)
              Material(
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
            Expanded(child: _buildBody(l10n, languageMissing, showThread)),
            if (showReplyBar && _controller.active != null)
              ChatReplyBar(
                showComposer: _controller.showComposer,
                recording: _controller.recording,
                sending: _controller.sending,
                controller: _composer,
                focusNode: _composerFocus,
                onMic: _toggleRecording,
                onWrite: _onWrite,
                onSend: () {
                  final text = _composer.text;
                  _composer.clear();
                  _controller.sendText(text);
                },
              )
            else if (showReplyBar &&
                _controller.starting &&
                _controller.showComposer)
              ChatReplyBar(
                showComposer: true,
                recording: false,
                sending: true,
                controller: _composer,
                focusNode: _composerFocus,
                onMic: () {},
                onWrite: () {},
                onSend: () {},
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
        onSpeak: _onSpeakStart,
        onWrite: _onWrite,
      );
    }
    final messages = _controller.active?.messages ?? const [];
    final extra = (_controller.transcribing ? 1 : 0) +
        (_controller.awaitingReply || _controller.starting ? 1 : 0) +
        (_controller.loadingConversation && messages.isEmpty ? 2 : 0);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(top: 8, bottom: 8),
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
