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

/// Side-by-side Last chat + History actions on the Talks hub.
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

  static const gap = 16.0;
  static const rowMinHeight = 76.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = conversation.title?.trim().isNotEmpty == true
        ? conversation.title!
        : l10n.chatUntitled;
    final timing = talksRelativeTalkedLabel(l10n, conversation.updatedAt, now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _TalksActionMiniCard(
                icon: Icons.forum_outlined,
                title: l10n.talksLastChat,
                subtitle: '${conversation.cefrLevel} · $timing',
                detail: title,
                onPressed: enabled ? onContinue : null,
                buttonKey: const ValueKey<String>('talks-last-chat'),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: _TalksActionMiniCard(
                icon: Icons.history,
                title: l10n.chatHistory,
                subtitle: l10n.talksHistorySubtitle,
                onPressed: enabled ? onHistory : null,
                buttonKey: const ValueKey<String>('talks-history'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TalksActionMiniCard extends StatelessWidget {
  const _TalksActionMiniCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onPressed,
    required this.buttonKey,
    this.detail,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? detail;
  final VoidCallback? onPressed;
  final Key buttonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onPressed != null;
    const tint = ChatStyle.green;
    final accent = enabled
        ? LearnHubTileChrome.accent(tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    final titleColor =
        enabled ? scheme.onSurface : scheme.onSurface.withValues(alpha: 0.45);

    return LearnHubTileChrome.wrap(
      fill: LearnHubTileChrome.wash(
        tint,
        scheme.surface,
        enabled: enabled,
        disabledFill: scheme.surfaceContainerHighest,
      ),
      border: LearnHubTileChrome.edge(tint, scheme, enabled: enabled),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: buttonKey,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: TalksContinueCard.rowMinHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 24),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        LearnHubIconWell(
                          icon: icon,
                          accent: accent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  height: 1.2,
                                  color: titleColor,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: titleColor.withValues(alpha: 0.58),
                                  fontWeight: FontWeight.w400,
                                  height: 1.25,
                                  fontSize: AppTypography.scaleFontSize(11),
                                ),
                              ),
                              if (detail != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  detail!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: titleColor.withValues(alpha: 0.72),
                                    fontWeight: FontWeight.w500,
                                    height: 1.2,
                                    fontSize: AppTypography.scaleFontSize(11),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 0,
                    child: Icon(
                      Icons.chevron_right_rounded,
                      size: 22,
                      color: accent.withValues(alpha: enabled ? 0.85 : 0.4),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
