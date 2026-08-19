import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/chat_cefr.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatInitiateButtons extends StatelessWidget {
  const ChatInitiateButtons({
    super.key,
    required this.selectedCefr,
    required this.onCefrChanged,
    required this.onLetAiChoose,
    this.enabled = true,
  });

  final String selectedCefr;
  final ValueChanged<String> onCefrChanged;
  final VoidCallback onLetAiChoose;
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
              padding: EdgeInsets.fromLTRB(
                28,
                16,
                28,
                ChatReplyBar.scrollClearance(context) + 12,
              ),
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
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: enabled ? onLetAiChoose : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: ChatStyle.green,
                        foregroundColor: ChatStyle.onGreen,
                        disabledBackgroundColor:
                            ChatStyle.green.withValues(alpha: 0.45),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        textStyle: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      child: Text(l10n.chatOpenerAgent),
                    ),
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

class ChatReplyBar extends StatelessWidget {
  const ChatReplyBar({
    super.key,
    required this.recording,
    required this.sending,
    required this.controller,
    required this.focusNode,
    required this.onMic,
    required this.onSend,
    this.nothingRecorded = false,
  });

  static const double fieldHeight = 48;
  static const double verticalPadding = 16;

  final bool recording;
  final bool sending;
  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onMic;
  final VoidCallback onSend;
  final bool nothingRecorded;

  static double scrollClearance(BuildContext context) {
    return fieldHeight +
        verticalPadding +
        MediaQuery.paddingOf(context).bottom;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final hasText = controller.text.trim().isNotEmpty;
            final showSend = hasText && !recording;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Material(
                    elevation: 3,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(24),
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      enabled: !recording && !sending,
                      autofocus: false,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      scrollPadding: EdgeInsets.zero,
                      onSubmitted: (_) {
                        if (showSend && !sending) onSend();
                      },
                      decoration: InputDecoration(
                        hintText: l10n.chatWriteHint,
                        filled: true,
                        fillColor:
                            theme.colorScheme.surface.withValues(alpha: 0.92),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ChatRoundIconButton(
                        icon: recording
                            ? Icons.stop_rounded
                            : showSend
                                ? Icons.arrow_upward_rounded
                                : Icons.mic_none_rounded,
                        filled: true,
                        pulsing: recording,
                        tooltip: recording
                            ? l10n.chatRecording
                            : showSend
                                ? l10n.chatWrite
                                : l10n.chatSpeak,
                        onPressed: sending
                            ? null
                            : recording || !showSend
                                ? onMic
                                : onSend,
                      ),
                      if (nothingRecorded)
                        Positioned(
                          bottom: 54,
                          right: 0,
                          child: IgnorePointer(
                            child: _ChatEmptyRecordingBadge(
                              label: l10n.chatNothingRecorded,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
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
      color: ChatStyle.green,
      elevation: 3,
      shadowColor: Colors.black26,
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
      duration: const Duration(milliseconds: 1000),
    );
    if (widget.pulsing) {
      _pulse.repeat();
    }
  }

  @override
  void didUpdateWidget(ChatRoundIconButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulsing && !_pulse.isAnimating) {
      _pulse.repeat();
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
        if (!widget.pulsing) return child!;
        final t = Curves.easeOut.transform(_pulse.value);
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Transform.scale(
              scale: 1.0 + (t * 0.72),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ChatStyle.green.withValues(alpha: (1 - t) * 0.42),
                  border: Border.all(
                    color: ChatStyle.green.withValues(alpha: (1 - t) * 0.85),
                    width: 2,
                  ),
                ),
              ),
            ),
            Transform.scale(
              scale: 1.0 + (0.06 * (1 - (2 * t - 1).abs())),
              child: child,
            ),
          ],
        );
      },
      child: Material(
        color: enabled ? bg : bg.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onPressed,
          child: SizedBox(
            width: 48,
            height: 48,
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
