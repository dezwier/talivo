import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/circular_header_action_button.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/common_widgets/screen_title_text.dart';
import 'package:archipelago/src/common_widgets/tips_badge_button.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class ChatTitleBar extends StatelessWidget {
  const ChatTitleBar({
    super.key,
    this.onDismiss,
    this.visible = true,
    this.showDismiss = false,
    this.onTipsPressed,
    this.tipsTooltip,
    this.title,
    this.icon,
  });

  final VoidCallback? onDismiss;
  final bool visible;
  final bool showDismiss;
  final VoidCallback? onTipsPressed;
  final String? tipsTooltip;
  final String? title;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (!visible) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return SizedBox(
      height: HeaderChipButton.defaultSize,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            icon ?? Icons.forum_outlined,
            size: 20,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ScreenTitleText(
              title: title ?? l10n.navChat,
              // Sub-screens pass their own title, which is not the Talks tab.
              brand: title == null ? l10n.cefrTrackCommunicationTitle : null,
            ),
          ),
          if (onTipsPressed != null)
            TipsBadgeButton(
              onPressed: onTipsPressed!,
              tooltip: tipsTooltip ?? l10n.talksHowToUseTalks,
            ),
          if (showDismiss) ...[
            if (onTipsPressed != null) const SizedBox(width: 8),
            CircularHeaderActionButton(
              key: const ValueKey<String>('talks-thread-dismiss'),
              icon: Icons.close_rounded,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: onDismiss,
            ),
          ],
        ],
      ),
    );
  }
}
