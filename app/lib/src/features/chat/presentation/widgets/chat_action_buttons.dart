import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatInitiateButtons extends StatelessWidget {
  const ChatInitiateButtons({
    super.key,
    required this.onSpeak,
    required this.onWrite,
    this.enabled = true,
  });

  final VoidCallback onSpeak;
  final VoidCallback onWrite;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            l10n.chatStartPrompt,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              Expanded(
                child: ChatModeButton(
                  icon: Icons.mic_none_rounded,
                  label: l10n.chatSpeak,
                  filled: true,
                  onPressed: enabled ? onSpeak : null,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: ChatModeButton(
                  icon: Icons.keyboard_rounded,
                  label: l10n.chatWrite,
                  filled: false,
                  onPressed: enabled ? onWrite : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ChatReplyBar extends StatelessWidget {
  const ChatReplyBar({
    super.key,
    required this.showComposer,
    required this.recording,
    required this.sending,
    required this.controller,
    required this.focusNode,
    required this.onMic,
    required this.onWrite,
    required this.onSend,
  });

  final bool showComposer;
  final bool recording;
  final bool sending;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onMic;
  final VoidCallback onWrite;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showComposer)
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      enabled: !recording,
                      autofocus: false,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onSend(),
                      decoration: InputDecoration(
                        hintText: l10n.chatWriteHint,
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.55),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: sending ? null : onSend,
                    style: IconButton.styleFrom(
                      backgroundColor: ChatStyle.green,
                      foregroundColor: ChatStyle.onGreen,
                    ),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                ],
              ),
            if (showComposer) const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ChatModeButton(
                    icon:
                        recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                    label: recording ? l10n.chatRecording : l10n.chatSpeak,
                    filled: true,
                    pulsing: recording,
                    onPressed: sending ? null : onMic,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ChatModeButton(
                    icon: Icons.keyboard_rounded,
                    label: l10n.chatWrite,
                    filled: false,
                    emphasized: showComposer && !recording,
                    onPressed: sending ? null : onWrite,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ChatModeButton extends StatefulWidget {
  const ChatModeButton({
    super.key,
    required this.icon,
    required this.label,
    required this.filled,
    this.onPressed,
    this.emphasized = false,
    this.pulsing = false,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback? onPressed;
  final bool emphasized;
  final bool pulsing;

  @override
  State<ChatModeButton> createState() => _ChatModeButtonState();
}

class _ChatModeButtonState extends State<ChatModeButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.pulsing) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(ChatModeButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulsing && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!widget.pulsing && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filled = widget.filled || widget.emphasized;
    final bg =
        filled ? ChatStyle.green : ChatStyle.greenSoft.withValues(alpha: 0.38);
    final fg = filled ? ChatStyle.onGreen : ChatStyle.onGreenSoft;
    final enabled = widget.onPressed != null;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final glow = widget.pulsing ? 0.18 + (_pulse.value * 0.28) : 0.0;
        return Transform.scale(
          scale: widget.pulsing ? 1.0 + (_pulse.value * 0.03) : 1.0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: glow == 0
                  ? const []
                  : [
                      BoxShadow(
                        color: ChatStyle.green.withValues(alpha: glow),
                        blurRadius: 18,
                        spreadRadius: 1,
                      ),
                    ],
            ),
            child: child,
          ),
        );
      },
      child: SizedBox(
        height: 76,
        child: Material(
          color: enabled ? bg : bg.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onPressed,
            splashColor: ChatStyle.greenDeep.withValues(alpha: 0.16),
            highlightColor: ChatStyle.green.withValues(alpha: 0.08),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(widget.icon, size: 28, color: fg),
                const SizedBox(height: 6),
                Text(
                  widget.label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
