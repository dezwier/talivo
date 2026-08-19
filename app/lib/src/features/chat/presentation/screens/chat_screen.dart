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

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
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
  double _viewportHeight = 0;
  bool _nothingRecorded = false;
  Timer? _nothingRecordedTimer;
  Timer? _keyboardScrollTimer;
  Timer? _amplitudeTimer;
  double? _recordingPeakDb;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final target = position.maxScrollExtent;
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
    final opening = inset > _keyboardInset + 1;
    _keyboardInset = inset;
    if (!opening) return;
    _schedulePinToLatest();
  }

  void _noteViewportHeight(double height) {
    final shrinking = _viewportHeight > 0 && height < _viewportHeight - 8;
    _viewportHeight = height;
    if (!shrinking || !widget.isCurrentTab) return;
    _schedulePinToLatest();
  }

  void _schedulePinToLatest() {
    _keyboardScrollTimer?.cancel();
    _keyboardScrollTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      _pinLatestAboveKeyboard();
    });
  }

  void _pinLatestAboveKeyboard() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final target = position.maxScrollExtent;
    if (target <= position.pixels + 0.5) return;
    position.animateTo(
      target,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  void _dismissKeyboard() {
    _pendingFocus = false;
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
    _controller.removeListener(_onControllerTick);
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    _nothingRecordedTimer?.cancel();
    _keyboardScrollTimer?.cancel();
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
    _startAmplitudeSampling();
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
      _recordingPeakDb =
          mergeRecordingPeakDb(_recordingPeakDb, amplitude.max);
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

  Future<void> _onLetAiChoose() async {
    _pendingFocus = false;
    _composerFocus.unfocus();
    await _controller.startConversation(
      ChatReplyModality.voice,
      opener: ChatOpener.agentTopic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        _noteViewportHeight(constraints.maxHeight);
        return ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
        final languageMissing =
            _boundLanguage == null || _boundLanguage!.isEmpty;
        final showThread = _controller.active != null || _controller.starting;
        final showReplyBar = !languageMissing;
        return Column(
          children: [
            Listener(
              onPointerDown: (_) => _dismissKeyboard(),
              child: ChatTitleBar(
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
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _dismissKeyboard,
                    child: _buildBody(l10n, languageMissing, showThread),
                  ),
                  if (showReplyBar)
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: ChatReplyBar(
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
          ],
        );
      },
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
        enabled: !_controller.sending && !_controller.recording,
        selectedCefr: _controller.selectedCefr,
        onCefrChanged: _controller.setSelectedCefr,
        onLetAiChoose: _onLetAiChoose,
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
    return ListView.builder(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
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
