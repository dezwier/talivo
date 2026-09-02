import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/talks_cefr_controller.dart';
import 'package:archipelago/src/features/chat/presentation/widgets/chat_action_buttons.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// CEFR buttons under the learning-language row on the settings App tab.
class SettingsAppCefrSection extends StatefulWidget {
  const SettingsAppCefrSection({super.key});

  @override
  State<SettingsAppCefrSection> createState() => _SettingsAppCefrSectionState();
}

class _SettingsAppCefrSectionState extends State<SettingsAppCefrSection> {
  String? _boundKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final user = context.watch<AuthProvider>().currentUser;
    final key = '${user?.id}|${user?.langLearning}|${user?.langNative}';
    if (key == _boundKey) return;
    _boundKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<TalksCefrController>().bindFromUser(user);
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final learning = user?.langLearning?.trim();
    if (user == null || learning == null || learning.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cefr = context.watch<TalksCefrController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.settingsLanguageLevel,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          l10n.settingsTalksLevelDescription,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 8),
        ChatCefrSelector(
          selected: cefr.effectiveCefr,
          onChanged: cefr.setLevel,
        ),
      ],
    );
  }
}
