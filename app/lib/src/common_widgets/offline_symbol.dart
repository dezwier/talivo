import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The app bar's symbol while there is no connection, in the bell's place; a tap shows, in place,
/// what works without a connection and what does not.
class OfflineSymbol extends StatelessWidget {
  const OfflineSymbol({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: AppLocalizations.of(context)!.offlineInfo,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(
          child: Icon(Icons.cloud_off_outlined, color: Theme.of(context).colorScheme.onSurface),
        ),
      ),
    );
  }
}
