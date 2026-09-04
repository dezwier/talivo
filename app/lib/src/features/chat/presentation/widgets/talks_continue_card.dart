import 'package:flutter/material.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

String talksRelativeTalkedLabel(
  AppLocalizations l10n,
  DateTime updatedAt, [
  DateTime? now,
]) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final day = DateTime(updatedAt.year, updatedAt.month, updatedAt.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return l10n.talksLastTalkedToday;
  if (diff == 1) return l10n.talksLastTalkedYesterday;
  final month = updatedAt.month.toString().padLeft(2, '0');
  final dayNum = updatedAt.day.toString().padLeft(2, '0');
  return '${updatedAt.year}-$month-$dayNum';
}

/// Wide Talks hub card: continue the last chat (primary) or open history.
class TalksContinueCard extends StatelessWidget {
  const TalksContinueCard({
    super.key,
    required this.conversation,
    required this.onContinue,
    required this.onHistory,
    this.now,
    this.enabled = true,
  });

  final AiConversationSummary conversation;
  final VoidCallback onContinue;
  final VoidCallback onHistory;
  final DateTime? now;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const tint = ChatStyle.green;
    final accent = enabled
        ? LearnHubTileChrome.accent(tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);
    final title = conversation.title?.trim().isNotEmpty == true
        ? conversation.title!
        : l10n.chatUntitled;
    final timing = talksRelativeTalkedLabel(l10n, conversation.updatedAt, now);

    final actionRadius = BorderRadius.circular(LearnHubTileChrome.radius);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: LearnHubTileChrome.wrap(
        fill: LearnHubTileChrome.wash(
          tint,
          scheme.surface,
          enabled: enabled,
          disabledFill: scheme.surfaceContainerHighest,
          strength: 0.7,
        ),
        border: LearnHubTileChrome.outline(scheme, enabled: enabled),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  LearnHubIconWell(
                    icon: Icons.forum_outlined,
                    accent: accent,
                    size: 44,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.talksLastChat,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                            color: titleColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${conversation.cefrLevel} · $timing',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: titleColor.withValues(alpha: 0.58),
                            fontWeight: FontWeight.w400,
                            height: 1.25,
                            fontSize: AppTypography.scaleFontSize(12),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton(
                      key: const ValueKey<String>('talks-last-chat'),
                      onPressed: enabled ? onContinue : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: ChatStyle.onGreen,
                        disabledBackgroundColor: accent.withValues(alpha: 0.35),
                        disabledForegroundColor:
                            ChatStyle.onGreen.withValues(alpha: 0.7),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: actionRadius,
                        ),
                      ),
                      child: Text(
                        l10n.talksContinue,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: AppTypography.scaleFontSize(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      key: const ValueKey<String>('talks-history'),
                      onPressed: enabled ? onHistory : null,
                      icon: const Icon(Icons.history, size: 18),
                      label: Text(
                        l10n.chatHistory,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        disabledForegroundColor:
                            scheme.onSurface.withValues(alpha: 0.38),
                        side: BorderSide(
                          color: enabled
                              ? accent.withValues(alpha: 0.35)
                              : scheme.outline.withValues(alpha: 0.22),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: actionRadius,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
