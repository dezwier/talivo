import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/talk_topic.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_action_buttons.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_hub_card_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class TalksFreeTalkCard extends StatelessWidget {
  const TalksFreeTalkCard({
    super.key,
    required this.languageName,
    required this.topicController,
    required this.topicFocus,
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
    const tint = LearnHubActionButton.reviewTint;
    final accent = courseHubAccent(tint, enabled: enabled, scheme: scheme);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);
    final name = languageName?.trim();
    final subtitle = (name == null || name.isEmpty)
        ? l10n.talksSpeakFreelyGeneric
        : l10n.talksSpeakFreely(name);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: CourseHubLandscapeCard(
        tint: tint,
        imageAsset: kTalksFreeTalkAsset,
        imageAlignment: const Alignment(0.15, 0.0),
        enabled: enabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.talksFreeTalkTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.15,
                color: titleColor,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: titleColor.withValues(alpha: 0.55),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 14),
            ListenableBuilder(
              listenable: topicController,
              builder: (context, _) {
                final hasText = topicController.text.trim().isNotEmpty;
                final showSend = hasText && !recording;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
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
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: ChatReplyBar.fieldHeight,
                      height: ChatReplyBar.fieldHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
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
                            color: accent,
                          ),
                          if (nothingRecorded)
                            Positioned(
                              bottom: 54,
                              right: 0,
                              child: IgnorePointer(
                                child: Material(
                                  color: accent,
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
                                            color: Colors.white,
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
            OutlinedButton.icon(
              onPressed: enabled && !sending ? onSurpriseMe : null,
              icon: const Icon(Icons.casino_outlined, size: 18),
              label: Text(l10n.talksSurpriseMe),
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(
                  color: accent.withValues(alpha: 0.45),
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _wellFill(ColorScheme scheme) {
  return scheme.brightness == Brightness.dark
      ? scheme.surfaceContainerHighest
      : Colors.white;
}
