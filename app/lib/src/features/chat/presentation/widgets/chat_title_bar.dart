import 'package:flutter/material.dart';
import 'package:archipelago/src/features/chat/domain/ai_conversation.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatTitleBar extends StatefulWidget {
  const ChatTitleBar({
    super.key,
    required this.title,
    required this.conversations,
    required this.activeId,
    required this.onNew,
    required this.onSelect,
    this.visible = true,
  });

  final String title;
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
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final width = box.size.width;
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
              offset: Offset(12, box.size.height - 2),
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
                    onNew: () {
                      setState(_removeOverlay);
                      widget.onNew();
                    },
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CompositedTransformTarget(
      link: _link,
      child: Material(
        color: theme.colorScheme.surface,
        child: InkWell(
          onTap: _toggle,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.45),
                ),
              ),
            ),
            child: SizedBox(
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Icon(
                        Icons.expand_more,
                        color: ChatStyle.greenDeep.withValues(alpha: 0.9),
                      ),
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

class _HistoryList extends StatelessWidget {
  const _HistoryList({
    required this.conversations,
    required this.activeId,
    required this.onNew,
    required this.onSelect,
  });

  final List<AiConversationSummary> conversations;
  final int? activeId;
  final VoidCallback onNew;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      shrinkWrap: true,
      children: [
        ListTile(
          dense: true,
          leading: const Icon(Icons.add, color: ChatStyle.green),
          title: Text(l10n.chatNewConversation),
          onTap: onNew,
        ),
        if (conversations.isEmpty)
          ListTile(
            dense: true,
            title: Text(
              l10n.chatNoConversations,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final item in conversations)
            ListTile(
              dense: true,
              selected: item.id == activeId,
              selectedTileColor: ChatStyle.greenSoft.withValues(alpha: 0.28),
              title: Text(
                item.title?.trim().isNotEmpty == true
                    ? item.title!
                    : l10n.chatUntitled,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(
                item.cefrLevel,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: ChatStyle.greenDeep,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onTap: () => onSelect(item.id),
            ),
      ],
    );
  }
}
