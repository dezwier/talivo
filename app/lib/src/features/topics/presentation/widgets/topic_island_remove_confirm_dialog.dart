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

/// Returns `null` if cancelled; `true` if co-owner share, `false` if viewer-only share.
Future<bool?> showTopicShareRoleConfirm(
  BuildContext context, {
  required String displayName,
}) async {
  final l10n = AppLocalizations.of(context)!;
  bool isCoOwner = false;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setLocalState) {
          return AlertDialog(
            title: Text(l10n.topicsShareConfirmTitle),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.topicsShareConfirmSubtitle(displayName)),
                const SizedBox(height: 16),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.topicsShareCoOwnerLabel),
                  value: isCoOwner,
                  onChanged: (v) => setLocalState(() => isCoOwner = v),
                ),
                const SizedBox(height: 8),
                Text(
                  isCoOwner
                      ? l10n.topicsShareCoOwnerDescription
                      : l10n.topicsShareViewerDescription,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.75),
                      ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: Text(l10n.commonCancelButton),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(isCoOwner),
                child: Text(l10n.topicsShareConfirmButton),
              ),
            ],
          );
        },
      );
    },
  );
  return result;
}
