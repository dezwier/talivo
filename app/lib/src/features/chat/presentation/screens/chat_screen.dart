import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_action_buttons.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_message_bubble.dart';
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
  final AudioRecorder _recorder = AudioRecorder();
  String? _boundLanguage;

  @override
  void initState() {
    super.initState();
    _controller = ChatController();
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

  Future<void> _syncLanguage({bool force = false}) async {
    final language =
        context.watch<AuthProvider>().currentUser?.langLearning?.trim();
    if (!force && language == _boundLanguage) return;
    _boundLanguage = language;
    await _controller.setLanguage(language);
  }

  @override
  void dispose() {
    _composer.dispose();
    _controller.dispose();
    _recorder.dispose();
    super.dispose();
  }

  Future<void> _toggleRecording() async {
    final l10n = AppLocalizations.of(context)!;
    if (_controller.recording) {
      final path = await _recorder.stop();
      _controller.setRecording(false);
      if (path == null) return;
      final bytes = await XFile(path).readAsBytes();
      await _controller.sendAudio(bytes);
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
    _controller.setRecording(true);
  }

  void _openHistory() {
    final l10n = AppLocalizations.of(context)!;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            final items = _controller.conversations;
            return SafeArea(
              child: ListView(
                children: [
                  ListTile(
                    leading: const Icon(Icons.add_comment_outlined),
                    title: Text(l10n.chatNewConversation),
                    onTap: () {
                      Navigator.pop(context);
                      _controller.closeActive();
                    },
                  ),
                  if (items.isEmpty)
                    ListTile(title: Text(l10n.chatNoConversations)),
                  for (final item in items)
                    ListTile(
                      title: Text(item.title?.trim().isNotEmpty == true
                          ? item.title!
                          : l10n.chatUntitled),
                      subtitle: Text(item.cefrLevel),
                      onTap: () {
                        Navigator.pop(context);
                        _controller.openConversation(item.id);
                      },
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final languageMissing = _boundLanguage == null || _boundLanguage!.isEmpty;
        return Stack(
          children: [
            Column(
              children: [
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
                Expanded(child: _buildBody(l10n, languageMissing)),
                if (_controller.active != null && !languageMissing)
                  ChatReplyBar(
                    showComposer: _controller.showComposer,
                    recording: _controller.recording,
                    sending: _controller.sending,
                    controller: _composer,
                    onMic: _toggleRecording,
                    onWrite: () => _controller.setShowComposer(true),
                    onSend: () {
                      final text = _composer.text;
                      _composer.clear();
                      _controller.sendText(text);
                    },
                  ),
              ],
            ),
            Positioned(
              right: 16,
              bottom: _controller.active != null ? 120 : 16,
              child: FloatingActionButton.small(
                heroTag: 'chat-history-fab',
                tooltip: l10n.chatHistory,
                onPressed: _openHistory,
                child: const Icon(Icons.chat_bubble_outline),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBody(AppLocalizations l10n, bool languageMissing) {
    if (languageMissing) {
      return Center(child: Text(l10n.chatPickLanguage));
    }
    if (_controller.active == null) {
      if (_controller.sending || _controller.loadingList) {
        return const Center(child: CircularProgressIndicator());
      }
      return ChatInitiateButtons(
        enabled: !_controller.sending,
        onSpeak: () => _controller.startConversation(ChatReplyModality.voice),
        onWrite: () => _controller.startConversation(ChatReplyModality.text),
      );
    }
    final messages = _controller.active!.messages;
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      itemCount: messages.length + (_controller.sending ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= messages.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final message = messages[index];
        return ChatMessageBubble(
          message: message,
          isPlaying: _controller.audio.isPlaying(message.id),
          onPlay: message.isUser ? null : () => _controller.playMessage(message),
        );
      },
    );
  }
}
