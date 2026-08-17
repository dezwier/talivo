import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/shared/providers/force_update_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Full-screen, non-dismissible overlay when [ForceUpdateProvider] requires an update.
class ForceUpdateGate extends StatelessWidget {
  const ForceUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Consumer<ForceUpdateProvider>(
      builder: (context, forceUpdate, _) {
        if (!forceUpdate.updateRequired) return child;
        final l10n = AppLocalizations.of(context)!;
        return PopScope(
          canPop: false,
          child: Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.system_update_alt,
                      size: 64,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      l10n.forceUpdateTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.forceUpdateBody,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 32),
                    FilledButton(
                      onPressed: forceUpdate.openStore,
                      child: Text(l10n.forceUpdateCta),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
