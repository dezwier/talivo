import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatTitleBar extends StatefulWidget {
  const ChatTitleBar({
    super.key,
    required this.conversations,
    required this.activeId,
    required this.onNew,
    required this.onSelect,
    this.visible = true,
  });

  final List<AiConversationSummary> conversations;
  final int? activeId;
  final VoidCallback onNew;
  final ValueChanged<int> onSelect;
  final bool visible;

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
    final badgeBox = _badgeKey.currentContext?.findRenderObject() as RenderBox?;
    final badgeHeight = badgeBox?.size.height ?? 36;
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
              offset: Offset(0, badgeHeight + 6),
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

  void _onNew() {
    if (_open) {
      setState(_removeOverlay);
    }
    widget.onNew();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
      child: Row(
        children: [
          Flexible(
            child: Align(
              alignment: Alignment.centerLeft,
              child: CompositedTransformTarget(
                key: _badgeKey,
                link: _link,
                child: _HistoryBadge(
                  label: l10n.chatHistory,
                  open: _open,
                  onTap: _toggle,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _NewConversationButton(
            tooltip: l10n.chatNewConversation,
            onPressed: _onNew,
          ),
        ],
      ),
    );
  }
}

class _HistoryBadge extends StatelessWidget {
  const _HistoryBadge({
    required this.label,
    required this.open,
    required this.onTap,
  });

  final String label;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: ChatStyle.greenSoft.withValues(alpha: 0.42),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: ChatStyle.onGreenSoft,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 2),
              AnimatedRotation(
                turns: open ? 0.5 : 0,
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  Icons.expand_more,
                  size: 20,
                  color: ChatStyle.greenDeep.withValues(alpha: 0.9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewConversationButton extends StatelessWidget {
  const _NewConversationButton({
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: ChatStyle.greenSoft.withValues(alpha: 0.42),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              Icons.add_comment_outlined,
              size: 20,
              color: ChatStyle.greenDeep,
            ),
          ),
        ),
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
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      shrinkWrap: true,
      children: [
        for (final item in conversations)
          ListTile(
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
                    item.title?.trim().isNotEmpty == true
                        ? item.title!
                        : l10n.chatUntitled,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            onTap: () => onSelect(item.id),
          ),
      ],
    );
  }
}
