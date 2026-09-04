import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/common_widgets/header_list_overlay.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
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
    this.title,
    this.icon,
  });

  final List<AiConversationSummary> conversations;
  final int? activeId;
  final VoidCallback? onDismiss;
  final ValueChanged<int> onSelect;
  final bool visible;
  final bool showDismiss;
  final bool showHistory;
  final String? title;
  final IconData? icon;

  @override
  State<ChatTitleBar> createState() => _ChatTitleBarState();
}

class _ChatTitleBarState extends State<ChatTitleBar> {
  final GlobalKey _badgeKey = GlobalKey();
  OverlayEntry? _entry;
  bool _open = false;

  @override
  void didUpdateWidget(ChatTitleBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.visible && _open) {
      setState(_removeOverlay);
    } else if (_open) {
      _entry?.markNeedsBuild();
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
    final overlay = Overlay.of(context);
    final top = headerListOverlayTop(buttonKey: _badgeKey, overlay: overlay);
    if (top == null) return;
    _entry = insertHeaderListOverlay(
      context: context,
      top: top,
      onDismiss: () => setState(_removeOverlay),
      child: _HistoryList(
        conversations: widget.conversations,
        activeId: widget.activeId,
        onSelect: (id) {
          setState(_removeOverlay);
          widget.onSelect(id);
        },
      ),
    );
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
            widget.icon ?? Icons.forum_outlined,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ScreenTitleText(
              title: widget.title ?? l10n.navChat,
              // Sub-screens pass their own title, which is not the Talks tab.
              brand: widget.title == null
                  ? l10n.cefrTrackCommunicationTitle
                  : null,
            ),
          ),
          if (widget.showHistory)
            HeaderChipButton(
              key: _badgeKey,
              icon: Icons.history,
              label: l10n.chatHistory,
              onPressed: _toggle,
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
      padding: const EdgeInsets.symmetric(vertical: 6),
      shrinkWrap: true,
      itemCount: conversations.length,
      separatorBuilder: (context, _) => const HeaderListOverlaySeparator(),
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
