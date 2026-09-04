import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/chat_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_action_buttons.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class TalksFreeTalkCard extends StatelessWidget {
  const TalksFreeTalkCard({
    super.key,
    required this.languageName,
    required this.topicController,
    required this.topicFocus,
    required this.modality,
    required this.onModalityChanged,
    required this.recording,
    required this.sending,
    required this.nothingRecorded,
    required this.onMic,
    required this.onSendTopic,
    required this.onSurpriseMe,
    this.enabled = true,
  });

  final String? languageName;
  final TextEditingController topicController;
  final FocusNode topicFocus;
  final ChatReplyModality modality;
  final ValueChanged<ChatReplyModality> onModalityChanged;
  final bool recording;
  final bool sending;
  final bool nothingRecorded;
  final VoidCallback onMic;
  final VoidCallback onSendTopic;
  final VoidCallback onSurpriseMe;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = ChatStyle.accentOn(scheme.brightness);
    final name = languageName?.trim();
    final subtitle = (name == null || name.isEmpty)
        ? l10n.talksSpeakFreelyGeneric
        : l10n.talksSpeakFreely(name);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: LearnHubTileChrome.clip(
        border: LearnHubTileChrome.outline(scheme, enabled: enabled),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                kTalksFreeTalkAsset,
                fit: BoxFit.cover,
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  // The photo is washed back so the card reads as a surface
                  // with text on it. Washing to white regardless of theme left
                  // dark mode with near-white `onSurface` text on a near-white
                  // card, so the wash follows the surface instead.
                  color: scheme.surface.withValues(alpha: 0.82),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.talksFreeTalkTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ListenableBuilder(
                    listenable: topicController,
                    builder: (context, _) {
                      final hasText = topicController.text.trim().isNotEmpty;
                      final showSend =
                          modality == ChatReplyModality.text && hasText;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: topicController,
                              focusNode: topicFocus,
                              enabled: enabled && !recording && !sending,
                              minLines: 1,
                              maxLines: 2,
                              textInputAction: showSend
                                  ? TextInputAction.send
                                  : TextInputAction.done,
                              onSubmitted: (_) {
                                if (showSend && enabled && !sending) {
                                  onSendTopic();
                                }
                              },
                              decoration: InputDecoration(
                                hintText: l10n.talksTopicHint,
                                filled: true,
                                fillColor: _wellFill(scheme),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 52,
                            height: 52,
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
                                  onPressed: !enabled || sending
                                      ? null
                                      : recording || !showSend
                                          ? onMic
                                          : onSendTopic,
                                ),
                                if (nothingRecorded)
                                  Positioned(
                                    bottom: 56,
                                    right: 0,
                                    child: IgnorePointer(
                                      child: Material(
                                        color: ChatStyle.green,
                                        elevation: 3,
                                        borderRadius: BorderRadius.circular(20),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          child: Text(
                                            l10n.chatNothingRecorded,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  color: ChatStyle.onGreen,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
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
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: enabled && !sending ? onSurpriseMe : null,
                        icon: const Icon(Icons.casino_outlined, size: 18),
                        label: Text(l10n.talksSurpriseMe),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(
                            color: accent.withValues(alpha: 0.55),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const Spacer(),
                      _VoiceTextToggle(
                        modality: modality,
                        onChanged:
                            enabled && !sending ? onModalityChanged : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VoiceTextToggle extends StatelessWidget {
  const _VoiceTextToggle({
    required this.modality,
    required this.onChanged,
  });

  final ChatReplyModality modality;
  final ValueChanged<ChatReplyModality>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _wellFill(scheme),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isDark
              ? scheme.outline.withValues(alpha: 0.35)
              : const Color(0xFFD6D3CC),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _VoiceTextChip(
            label: l10n.talksVoice,
            icon: Icons.graphic_eq_rounded,
            selected: modality == ChatReplyModality.voice,
            onTap: onChanged == null
                ? null
                : () => onChanged!(ChatReplyModality.voice),
          ),
          _VoiceTextChip(
            label: l10n.talksText,
            icon: Icons.keyboard_alt_outlined,
            selected: modality == ChatReplyModality.text,
            onTap: onChanged == null
                ? null
                : () => onChanged!(ChatReplyModality.text),
          ),
        ],
      ),
    );
  }
}

class _VoiceTextChip extends StatelessWidget {
  const _VoiceTextChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The unselected ink is a near-black green picked against the white shell;
    // on the dark shell it needs to come off `onSurface` instead.
    final foreground = selected
        ? ChatStyle.onGreen
        : scheme.brightness == Brightness.dark
            ? scheme.onSurface.withValues(alpha: 0.7)
            : ChatStyle.onGreenSoft;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? ChatStyle.green : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fill for the inset wells on the free-talk card — the topic field and the
/// voice/text toggle. Both are white against the light card; on the dark card
/// they have to lift off the surface instead of blazing against it.
Color _wellFill(ColorScheme scheme) {
  return scheme.brightness == Brightness.dark
      ? scheme.surfaceContainerHighest
      : Colors.white;
}
