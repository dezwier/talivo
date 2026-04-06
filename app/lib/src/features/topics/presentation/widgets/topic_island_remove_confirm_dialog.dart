import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

Future<bool> showTopicIslandRemovePublicConfirm(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text(l10n.topicsRemoveTopicIslandConfirmTitle),
        content: Text(l10n.topicsRemovePublicTopicConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: Text(l10n.topicsRemoveFromCardsConfirmButton),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

Future<bool> showTopicIslandRemoveSharedConfirm(
  BuildContext context, {
  required String creatorDisplayName,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text(l10n.topicsRemoveTopicIslandConfirmTitle),
        content: Text(l10n.topicsRemoveSharedTopicConfirmMessage(creatorDisplayName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: Text(l10n.topicsRemoveFromCardsConfirmButton),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

Future<bool> showTopicUnshareUserConfirm(
  BuildContext context, {
  required String userDisplayName,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text(l10n.topicsUnshareUserConfirmTitle),
        content: Text(l10n.topicsUnshareUserConfirmMessage(userDisplayName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: Text(l10n.topicsRemoveFromCardsConfirmButton),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
