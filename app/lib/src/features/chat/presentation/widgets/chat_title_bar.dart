import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_continue_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatTitleBar extends StatefulWidget {
  const ChatTitleBar({
    super.key,
    required this.conversations,
    required this.activeId,
    required this.onSelect,
    this.onDismiss,
    this.visible = true,
    this.showDismiss = false,
    this.showHistory = true,
  });

  final List<AiConversationSummary> conversations;
  final int? activeId;
  final VoidCallback? onDismiss;
  final ValueChanged<int> onSelect;
  final bool visible;
  final bool showDismiss;
  final bool showHistory;

  @override
  State<ChatTitleBar> createState() => _ChatTitleBarState();
}

class _ChatTitleBarState extends State<ChatTitleBar> {
  final LayerLink _link = LayerLink();
  final GlobalKey _badgeKey = GlobalKey();
  OverlayEntry? _entry;
  bool _open = false;

  @override
  void didUpdateWidget(ChatTitleBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible && _open) {
      setState(_removeOverlay);
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
    _open = false;
  }

  void _toggle() {
    if (_open) {
      setState(_removeOverlay);
      return;
    }
    final width = MediaQuery.sizeOf(context).width;
    _entry = OverlayEntry(
      builder: (context) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () {
                  setState(_removeOverlay);
                },
              ),
            ),
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(0, 6),
              child: Material(
                elevation: 10,
                color: Theme.of(context).colorScheme.surface,
                shadowColor: Colors.black.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: 320,
                    minWidth: 220,
                    maxWidth: width - 24,
                  ),
                  child: _HistoryList(
                    conversations: widget.conversations,
                    activeId: widget.activeId,
                    onSelect: (id) {
                      setState(_removeOverlay);
                      widget.onSelect(id);
                    },
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    Overlay.of(context).insert(_entry!);
    setState(() => _open = true);
  }

  void _onDismiss() {
    if (_open) {
      setState(_removeOverlay);
    }
    widget.onDismiss?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return SizedBox(
      height: HeaderChipButton.defaultSize,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.forum_outlined,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              l10n.navChat,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (widget.showHistory)
            CompositedTransformTarget(
              key: _badgeKey,
              link: _link,
              child: HeaderChipButton(
                icon: Icons.history,
                label: l10n.chatHistory,
                onPressed: _toggle,
              ),
            ),
          if (widget.showDismiss) ...[
            if (widget.showHistory) const SizedBox(width: 8),
            CircularHeaderActionButton(
              key: const ValueKey<String>('talks-thread-dismiss'),
              icon: Icons.close_rounded,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: _onDismiss,
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({
    required this.conversations,
    required this.activeId,
    required this.onSelect,
  });

  final List<AiConversationSummary> conversations;
  final int? activeId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    if (conversations.isEmpty) {
      return ListTile(
        dense: true,
        title: Text(
          l10n.chatNoConversations,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 4),
      shrinkWrap: true,
      itemCount: conversations.length,
      separatorBuilder: (context, _) => Divider(
        height: 1,
        thickness: 1,
        color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        indent: 16,
        endIndent: 16,
      ),
      itemBuilder: (context, index) {
        final item = conversations[index];
        final title = item.title?.trim().isNotEmpty == true
            ? item.title!
            : l10n.chatUntitled;
        return ListTile(
          dense: true,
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
          subtitle: Text(
            talksRelativeTalkedLabel(l10n, item.updatedAt),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          onTap: () => onSelect(item.id),
        );
      },
    );
  }
}
