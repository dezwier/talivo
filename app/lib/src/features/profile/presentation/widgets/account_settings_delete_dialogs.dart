import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shows a confirmation dialog for "Delete all data (keep account)".
/// Returns true if user confirmed, false otherwise.
Future<bool> showDeleteAllDataDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmController = TextEditingController();
  try {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final text = confirmController.text.trim();
          final canConfirm = text == 'DELETE DATA';
          return AlertDialog(
            title: Text(l10n.settingsDeleteAllDataDialogTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.settingsDeleteAllDataDialogBody),
                  const SizedBox(height: 20),
                  Text(l10n.settingsDeleteAllDataConfirmPrompt),
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirmController,
                    decoration: InputDecoration(
                      hintText: l10n.settingsDeleteAllDataConfirmHint,
                      border: const OutlineInputBorder(),
                      errorBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.commonCancelButton),
              ),
              TextButton(
                onPressed: canConfirm ? () => Navigator.of(ctx).pop(true) : null,
                child: Text(
                  l10n.settingsDeleteAllDataButton,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            ],
          );
        },
      ),
    );
    return confirmed == true;
  } finally {
    confirmController.dispose();
  }
}

/// Shows a confirmation dialog for "Delete account".
/// Returns true if user confirmed, false otherwise.
Future<bool> showDeleteAccountDialog(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmController = TextEditingController();
  try {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final text = confirmController.text.trim();
          final canConfirm = text == 'DELETE';
          return AlertDialog(
            title: Text(l10n.settingsDeleteAccountDialogTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.settingsDeleteAccountDialogBody),
                  const SizedBox(height: 20),
                  Text(l10n.settingsDeleteAccountConfirmPrompt),
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirmController,
                    decoration: InputDecoration(
                      hintText: l10n.settingsDeleteAccountConfirmHint,
                      border: const OutlineInputBorder(),
                      errorBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
                      ),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.commonCancelButton),
              ),
              TextButton(
                onPressed: canConfirm ? () => Navigator.of(ctx).pop(true) : null,
                child: Text(
                  l10n.settingsDeleteAccountButton,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            ],
          );
        },
      ),
    );
    return confirmed == true;
  } finally {
    confirmController.dispose();
  }
}
