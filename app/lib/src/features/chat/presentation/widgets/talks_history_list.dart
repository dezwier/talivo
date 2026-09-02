import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class TalksHistoryList extends StatelessWidget {
  const TalksHistoryList({
    super.key,
    required this.conversations,
    required this.onSelect,
    this.header,
    this.activeId,
  });

  final List<AiConversationSummary> conversations;
  final ValueChanged<int> onSelect;
  final Widget? header;
  final int? activeId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (header != null) header!,
        if (conversations.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: Text(
              l10n.chatNoConversations,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (var i = 0; i < conversations.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ListTile(
                selected: conversations[i].id == activeId,
                selectedTileColor: ChatStyle.greenSoft.withValues(alpha: 0.28),
                title: Row(
                  children: [
                    Text(
                      conversations[i].cefrLevel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: ChatStyle.greenDeep,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        conversations[i].title?.trim().isNotEmpty == true
                            ? conversations[i].title!
                            : l10n.chatUntitled,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                onTap: () => onSelect(conversations[i].id),
              ),
            ),
          ],
      ],
    );
  }
}
