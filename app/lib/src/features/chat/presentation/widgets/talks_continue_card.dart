import 'package:flutter/material.dart';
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

class TalksContinueCard extends StatelessWidget {
  const TalksContinueCard({
    super.key,
    required this.conversation,
    required this.onContinue,
    this.now,
    this.enabled = true,
  });

  final AiConversationSummary conversation;
  final VoidCallback onContinue;
  final DateTime? now;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final title = conversation.title?.trim().isNotEmpty == true
        ? conversation.title!
        : l10n.chatUntitled;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: LearnHubTileChrome.clip(
        color: scheme.surface,
        border: LearnHubTileChrome.outline(scheme, enabled: enabled),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: ChatStyle.greenSoft.withValues(alpha: 0.45),
                child: const Icon(
                  Icons.forum_outlined,
                  color: ChatStyle.greenDeep,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${conversation.cefrLevel} · ${talksRelativeTalkedLabel(l10n, conversation.updatedAt, now)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: enabled ? onContinue : null,
                style: FilledButton.styleFrom(
                  backgroundColor: ChatStyle.green,
                  foregroundColor: ChatStyle.onGreen,
                  visualDensity: VisualDensity.compact,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(l10n.talksContinue),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
