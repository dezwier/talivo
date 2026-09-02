import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class TalksHistoryList extends StatelessWidget {
  const TalksHistoryList({
    super.key,
    required this.conversations,
    required this.onSelect,
    this.activeId,
  });

  final List<AiConversationSummary> conversations;
  final ValueChanged<int> onSelect;
  final int? activeId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (conversations.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Text(
          l10n.chatNoConversations,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
      itemCount: conversations.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = conversations[index];
        final title = item.title?.trim().isNotEmpty == true
            ? item.title!
            : l10n.chatUntitled;
        return ListTile(
          selected: item.id == activeId,
          selectedTileColor: ChatStyle.greenSoft.withValues(alpha: 0.28),
          title: Row(
            children: [
              Text(
                item.cefrLevel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: ChatStyle.greenDeep,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          onTap: () => onSelect(item.id),
        );
      },
    );
  }
}
