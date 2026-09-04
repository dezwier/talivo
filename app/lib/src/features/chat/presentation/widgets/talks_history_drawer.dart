import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_continue_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const kTalksHistoryDrawerInitialSize = 0.45;
const kTalksHistoryDrawerMaxSize = 0.9;

Future<void> showTalksHistoryDrawer({
  required BuildContext context,
  required List<AiConversationSummary> conversations,
  int? activeId,
  required ValueChanged<int> onSelect,
  DateTime? now,
  double initialChildSize = kTalksHistoryDrawerInitialSize,
  List<double>? snapSizes = const [kTalksHistoryDrawerInitialSize],
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (sheetContext) {
      return DraggableSheetWrapper(
        initialChildSize: initialChildSize,
        minChildSize: 0.25,
        maxChildSize: kTalksHistoryDrawerMaxSize,
        snapSizes: snapSizes,
        childBuilder: (scrollController) => TalksHistoryDrawer(
          conversations: conversations,
          activeId: activeId,
          scrollController: scrollController,
          now: now,
          onSelect: (id) {
            Navigator.of(sheetContext).pop();
            onSelect(id);
          },
        ),
      );
    },
  );
}

class TalksHistoryDrawer extends StatelessWidget {
  const TalksHistoryDrawer({
    super.key,
    required this.conversations,
    required this.scrollController,
    required this.onSelect,
    this.activeId,
    this.now,
  });

  final List<AiConversationSummary> conversations;
  final int? activeId;
  final ScrollController scrollController;
  final ValueChanged<int> onSelect;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final drawerColor = theme.brightness == Brightness.dark
        ? AppColors.darkBackground
        : AppColors.lightBackground;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          key: const ValueKey<String>('talks-history-drawer'),
          height: constraints.maxHeight,
          decoration: BoxDecoration(
            color: drawerColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(
                  l10n.chatHistory,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.2),
              ),
              Expanded(
                child: conversations.isEmpty
                    ? ListTile(
                        title: Text(
                          l10n.chatNoConversations,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: conversations.length,
                        separatorBuilder: (context, _) => Divider(
                          height: 1,
                          indent: 16,
                          endIndent: 16,
                          color: colorScheme.outline.withValues(alpha: 0.12),
                        ),
                        itemBuilder: (context, index) {
                          final item = conversations[index];
                          final title = item.title?.trim().isNotEmpty == true
                              ? item.title!
                              : l10n.chatUntitled;
                          return ListTile(
                            selected: item.id == activeId,
                            selectedTileColor:
                                ChatStyle.greenSoft.withValues(alpha: 0.28),
                            title: Row(
                              children: [
                                Text(
                                  item.cefrLevel,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: ChatStyle.accentOn(
                                      theme.brightness,
                                    ),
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
                            subtitle: Text(
                              talksRelativeTalkedLabel(
                                l10n,
                                item.updatedAt,
                                now,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            onTap: () => onSelect(item.id),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
