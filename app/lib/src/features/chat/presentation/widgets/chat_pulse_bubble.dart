import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';

/// Soft pulsing bubble used instead of a spinner while a turn is in flight.
class ChatPulseBubble extends StatefulWidget {
  const ChatPulseBubble({
    super.key,
    required this.isUser,
  });

  final bool isUser;

  @override
  State<ChatPulseBubble> createState() => _ChatPulseBubbleState();
}

class _ChatPulseBubbleState extends State<ChatPulseBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _pulse = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = widget.isUser;
    final base =
        isUser ? ChatStyle.green : theme.colorScheme.surfaceContainerHighest;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = 0.42 + (_pulse.value * 0.46);
          return Opacity(
            opacity: t,
            child: Container(
              width: 92,
              margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: base.withValues(alpha: isUser ? 0.88 : 1),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(16),
                  topRight: const Radius.circular(16),
                  bottomLeft: Radius.circular(isUser ? 16 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 16),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Dot(
                      delay: 0,
                      color: isUser
                          ? ChatStyle.onGreen
                          : theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  _Dot(
                      delay: 0.2,
                      color: isUser
                          ? ChatStyle.onGreen
                          : theme.colorScheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  _Dot(
                      delay: 0.4,
                      color: isUser
                          ? ChatStyle.onGreen
                          : theme.colorScheme.onSurfaceVariant),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.delay, required this.color});

  final double delay;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 7,
      height: 7,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.55 + delay * 0.3),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
