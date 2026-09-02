import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/common_widgets/copied_badge.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';

class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    this.onPlay,
    this.isPlaying = false,
  });

  final AiMessage message;
  final VoidCallback? onPlay;
  final bool isPlaying;

  void _copyMessage(BuildContext context, Offset globalPosition) {
    final text = message.text.trim();
    if (text.isEmpty) return;
    Clipboard.setData(ClipboardData(text: text));
    showCopiedBadgeAt(context, globalPosition);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.isUser;
    final bubbleColor =
        isUser ? ChatStyle.green : theme.colorScheme.surfaceContainerHighest;
    final textColor = isUser ? ChatStyle.onGreen : theme.colorScheme.onSurface;
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.72,
      ),
      child: GestureDetector(
        onLongPressStart: (details) =>
            _copyMessage(context, details.globalPosition),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(isUser ? 16 : 4),
              bottomRight: Radius.circular(isUser ? 4 : 16),
            ),
          ),
          child: Text(
            message.text,
            style: theme.textTheme.bodyLarge?.copyWith(color: textColor),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) bubble,
          if (!isUser && onPlay != null) ...[
            const SizedBox(width: 4),
            _BubbleAudioButton(isPlaying: isPlaying, onPressed: onPlay!),
          ],
          if (isUser) bubble,
        ],
      ),
    );
  }
}

class _BubbleAudioButton extends StatelessWidget {
  const _BubbleAudioButton({
    required this.isPlaying,
    required this.onPressed,
  });

  final bool isPlaying;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ChatStyle.greenSoft.withValues(alpha: 0.42),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            isPlaying ? Icons.stop_rounded : Icons.volume_up_rounded,
            size: 18,
            color: ChatStyle.greenDeep,
          ),
        ),
      ),
    );
  }
}
