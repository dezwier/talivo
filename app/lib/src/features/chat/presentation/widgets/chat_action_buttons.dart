import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/chat_cefr.dart';
import 'package:archipelago/src/features/chat/domain/chat_opener.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatInitiateButtons extends StatelessWidget {
  const ChatInitiateButtons({
    super.key,
    required this.onSpeak,
    required this.onWrite,
    required this.selectedCefr,
    required this.onCefrChanged,
    required this.selectedOpener,
    required this.onOpenerChanged,
    this.enabled = true,
  });

  final VoidCallback onSpeak;
  final VoidCallback onWrite;
  final String selectedCefr;
  final ValueChanged<String> onCefrChanged;
  final ChatOpener selectedOpener;
  final ValueChanged<ChatOpener> onOpenerChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context)
              .colorScheme
              .onSurfaceVariant
              .withValues(alpha: 0.85),
        );
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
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
                  const SizedBox(height: 22),
                  ChatCefrSelector(
                    selected: selectedCefr,
                    onChanged: enabled ? onCefrChanged : null,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.chatLevelHint,
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                  const SizedBox(height: 22),
                  ChatOpenerSelector(
                    selected: selectedOpener,
                    onChanged: enabled ? onOpenerChanged : null,
                    userLabel: l10n.chatOpenerUser,
                    agentLabel: l10n.chatOpenerAgent,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    selectedOpener == ChatOpener.userFirst
                        ? l10n.chatOpenerUserHint
                        : l10n.chatOpenerAgentHint,
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                  const SizedBox(height: 28),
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
            ),
          ),
        );
      },
    );
  }
}

class ChatCefrSelector extends StatelessWidget {
  const ChatCefrSelector({
    super.key,
    required this.selected,
    this.onChanged,
  });

  final String selected;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < chatCefrLevels.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _CefrLevelButton(
              label: chatCefrLevels[i],
              selected: selected == chatCefrLevels[i],
              onPressed: onChanged == null
                  ? null
                  : () => onChanged!(chatCefrLevels[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _CefrLevelButton extends StatelessWidget {
  const _CefrLevelButton({
    required this.label,
    required this.selected,
    this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? ChatStyle.green
        : ChatStyle.greenSoft.withValues(alpha: 0.28);
    final fg = selected ? ChatStyle.onGreen : ChatStyle.onGreenSoft;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: 40,
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

class ChatOpenerSelector extends StatelessWidget {
  const ChatOpenerSelector({
    super.key,
    required this.selected,
    required this.userLabel,
    required this.agentLabel,
    this.onChanged,
  });

  final ChatOpener selected;
  final String userLabel;
  final String agentLabel;
  final ValueChanged<ChatOpener>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _OpenerButton(
            label: userLabel,
            selected: selected == ChatOpener.userFirst,
            onPressed: onChanged == null
                ? null
                : () => onChanged!(ChatOpener.userFirst),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _OpenerButton(
            label: agentLabel,
            selected: selected == ChatOpener.agentTopic,
            onPressed: onChanged == null
                ? null
                : () => onChanged!(ChatOpener.agentTopic),
          ),
        ),
      ],
    );
  }
}

class _OpenerButton extends StatelessWidget {
  const _OpenerButton({
    required this.label,
    required this.selected,
    this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? ChatStyle.green
        : ChatStyle.greenSoft.withValues(alpha: 0.28);
    final fg = selected ? ChatStyle.onGreen : ChatStyle.onGreenSoft;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: 56,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: fg,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      height: 1.15,
                    ),
              ),
            ),
          ),
        ),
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
    this.nothingRecorded = false,
  });

  static const double buttonHeight = 76;
  static const double verticalPadding = 16;
  static const double badgeHeight = 34;

  final bool showComposer;
  final bool recording;
  final bool sending;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onMic;
  final VoidCallback onWrite;
  final VoidCallback onSend;
  final bool nothingRecorded;

  static double scrollClearance(
    BuildContext context, {
    required bool nothingRecorded,
  }) {
    return buttonHeight +
        verticalPadding +
        MediaQuery.paddingOf(context).bottom +
        (nothingRecorded ? badgeHeight : 0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (nothingRecorded) ...[
              _ChatEmptyRecordingBadge(label: l10n.chatNothingRecorded),
              const SizedBox(height: 8),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: ChatModeButton(
                    icon:
                        recording ? Icons.stop_rounded : Icons.mic_none_rounded,
                    label: recording ? l10n.chatRecording : l10n.chatSpeak,
                    filled: true,
                    opaque: true,
                    pulsing: recording,
                    onPressed: sending ? null : onMic,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: showComposer
                      ? SizedBox(
                          height: buttonHeight,
                          child: Material(
                            elevation: 3,
                            shadowColor: Colors.black26,
                            borderRadius: BorderRadius.circular(22),
                            child: TextField(
                              controller: controller,
                              focusNode: focusNode,
                              enabled: !recording,
                              autofocus: false,
                              minLines: 1,
                              maxLines: 4,
                              textInputAction: TextInputAction.send,
                              scrollPadding: const EdgeInsets.only(bottom: 24),
                              onSubmitted: (_) => onSend(),
                              onTapOutside: (_) =>
                                  FocusManager.instance.primaryFocus?.unfocus(),
                              decoration: InputDecoration(
                                hintText: l10n.chatWriteHint,
                                filled: true,
                                fillColor: theme.colorScheme.surface
                                    .withValues(alpha: 0.92),
                                suffixIcon: IconButton(
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                  color: ChatStyle.onGreen,
                                  style: IconButton.styleFrom(
                                    backgroundColor: sending || recording
                                        ? ChatStyle.green
                                            .withValues(alpha: 0.45)
                                        : ChatStyle.green,
                                  ),
                                  onPressed:
                                      sending || recording ? null : onSend,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.fromLTRB(
                                  16,
                                  18,
                                  8,
                                  18,
                                ),
                              ),
                            ),
                          ),
                        )
                      : ChatModeButton(
                          icon: Icons.keyboard_rounded,
                          label: l10n.chatWrite,
                          filled: false,
                          opaque: true,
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

class _ChatEmptyRecordingBadge extends StatelessWidget {
  const _ChatEmptyRecordingBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: ChatStyle.greenDeep,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: ChatStyle.onGreen,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.1,
              ),
        ),
      ),
    );
  }
}

class ChatRoundIconButton extends StatefulWidget {
  const ChatRoundIconButton({
    super.key,
    required this.icon,
    required this.filled,
    this.onPressed,
    this.pulsing = false,
    this.tooltip,
  });

  final IconData icon;
  final bool filled;
  final VoidCallback? onPressed;
  final bool pulsing;
  final String? tooltip;

  @override
  State<ChatRoundIconButton> createState() => _ChatRoundIconButtonState();
}

class _ChatRoundIconButtonState extends State<ChatRoundIconButton>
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
  void didUpdateWidget(ChatRoundIconButton oldWidget) {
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
    final bg = widget.filled
        ? ChatStyle.green
        : ChatStyle.greenSoft.withValues(alpha: 0.38);
    final fg = widget.filled ? ChatStyle.onGreen : ChatStyle.onGreenSoft;
    final enabled = widget.onPressed != null;
    final button = AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final glow = widget.pulsing ? 0.18 + (_pulse.value * 0.28) : 0.0;
        return Transform.scale(
          scale: widget.pulsing ? 1.0 + (_pulse.value * 0.04) : 1.0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: glow == 0
                  ? const []
                  : [
                      BoxShadow(
                        color: ChatStyle.green.withValues(alpha: glow),
                        blurRadius: 14,
                        spreadRadius: 1,
                      ),
                    ],
            ),
            child: child,
          ),
        );
      },
      child: Material(
        color: enabled ? bg : bg.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(widget.icon, color: fg, size: 22),
          ),
        ),
      ),
    );
    final tooltip = widget.tooltip;
    if (tooltip == null) return button;
    return Tooltip(message: tooltip, child: button);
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
    this.opaque = false,
  });

  final IconData icon;
  final String label;
  final bool filled;
  final VoidCallback? onPressed;
  final bool emphasized;
  final bool pulsing;
  final bool opaque;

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
    final bg = filled
        ? ChatStyle.green
        : ChatStyle.greenSoft.withValues(alpha: widget.opaque ? 0.94 : 0.38);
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
          elevation: widget.opaque ? 3 : 0,
          shadowColor: Colors.black26,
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
