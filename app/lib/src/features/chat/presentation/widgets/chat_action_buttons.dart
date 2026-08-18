import 'package:flutter/material.dart';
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
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            l10n.chatStartPrompt,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: _BigModeButton(
                  icon: Icons.mic,
                  label: l10n.chatSpeak,
                  onPressed: enabled ? onSpeak : null,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _BigModeButton(
                  icon: Icons.keyboard,
                  label: l10n.chatWrite,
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
    required this.onMic,
    required this.onWrite,
    required this.onSend,
  });

  final bool showComposer;
  final bool recording;
  final bool sending;
  final TextEditingController controller;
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
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showComposer)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      enabled: !sending,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onSend(),
                      decoration: InputDecoration(
                        hintText: l10n.chatWriteHint,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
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
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            if (showComposer) const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _BigModeButton(
                    icon: recording ? Icons.stop : Icons.mic,
                    label: recording ? l10n.chatRecording : l10n.chatSpeak,
                    emphasize: recording,
                    onPressed: sending ? null : onMic,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _BigModeButton(
                    icon: Icons.keyboard,
                    label: l10n.chatWrite,
                    emphasize: showComposer && !recording,
                    onPressed: sending ? null : onWrite,
                    color: theme.colorScheme.secondaryContainer,
                    foreground: theme.colorScheme.onSecondaryContainer,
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

class _BigModeButton extends StatelessWidget {
  const _BigModeButton({
    required this.icon,
    required this.label,
    this.onPressed,
    this.emphasize = false,
    this.color,
    this.foreground,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool emphasize;
  final Color? color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bg = color ??
        (emphasize
            ? theme.colorScheme.primary
            : theme.colorScheme.primaryContainer);
    final fg = foreground ??
        (emphasize
            ? theme.colorScheme.onPrimary
            : theme.colorScheme.onPrimaryContainer);
    return SizedBox(
      height: 88,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 32),
            const SizedBox(height: 6),
            Text(label, style: theme.textTheme.titleMedium?.copyWith(color: fg)),
          ],
        ),
      ),
    );
  }
}
