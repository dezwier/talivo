import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_title_bar.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/talks_thread_dismiss_swipe.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Full-screen Talks overlay shown when a non-admin starts a conversation.
class TalksComingSoonOverlay extends StatelessWidget {
  const TalksComingSoonOverlay({
    super.key,
    required this.onDismiss,
    this.visible = true,
  });

  final VoidCallback onDismiss;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return talksThreadDismissScope(
      enabled: true,
      onDismiss: onDismiss,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: ChatTitleBar(
              visible: visible,
              showDismiss: true,
              onDismiss: onDismiss,
            ),
          ),
          const Expanded(child: TalksComingSoonPanel()),
        ],
      ),
    );
  }
}

/// Centered Talks "coming soon" announcement.
class TalksComingSoonPanel extends StatelessWidget {
  const TalksComingSoonPanel({super.key});

  static const keyName = 'talks-coming-soon';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = ChatStyle.accentOn(scheme.brightness);
    return KeyedSubtree(
      key: const ValueKey<String>(keyName),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 0, 32, 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.14),
              ),
              child: Icon(
                Icons.forum_outlined,
                size: 38,
                color: accent,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              l10n.talksComingSoonTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                height: 1.15,
                fontSize: AppTypography.scaleFontSize(26),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.talksComingSoonBody,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.58),
                height: 1.45,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
