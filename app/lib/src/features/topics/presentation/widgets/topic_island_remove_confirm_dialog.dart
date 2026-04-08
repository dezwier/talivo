import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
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

Future<bool> showTopicCancelShareRequestConfirm(
  BuildContext context, {
  required String userDisplayName,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text(l10n.topicsCancelShareRequestConfirmTitle),
        content: Text(
          l10n.topicsCancelShareRequestConfirmMessage(userDisplayName),
        ),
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
            child: Text(l10n.topicsCancelShareRequestButton),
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

/// Same layout as [showTopicShareRoleConfirm]; saves the new co-owner flag for an
/// already-shared user. Returns `true` if saved, `null` if cancelled.
Future<bool?> showTopicShareChangeRole(
  BuildContext context, {
  required String displayName,
  required int topicId,
  required int targetUserId,
  required bool initialIsCoOwner,
  ValueChanged<Topic>? onTopicUpdated,
}) async {
  final l10n = AppLocalizations.of(context)!;
  bool isCoOwner = initialIsCoOwner;
  bool saving = false;

  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: !saving,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setLocalState) {
          Future<void> handleSave() async {
            if (isCoOwner == initialIsCoOwner || saving) return;
            setLocalState(() => saving = true);
            final apiResult = await TopicService.shareTopic(
              topicId,
              targetUserId: targetUserId,
              isCoOwner: isCoOwner,
            );
            if (!ctx.mounted) return;
            setLocalState(() => saving = false);
            if (apiResult['success'] == true) {
              if (apiResult['topic'] != null) {
                onTopicUpdated?.call(apiResult['topic'] as Topic);
              }
              AppSnackbar.showSuccess(
                ctx,
                'Access changed to ${isCoOwner ? 'co-owner' : 'viewer'}',
              );
              Navigator.of(ctx).pop(true);
            } else {
              AppSnackbar.showError(
                ctx,
                apiResult['error'] as String? ??
                    AppLocalizations.of(ctx)!.topicsTopicUpdateFailed,
              );
            }
          }

          return AlertDialog(
            title: Text(l10n.topicsAccessSettingsTitle),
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
                  onChanged: saving
                      ? null
                      : (v) => setLocalState(() => isCoOwner = v),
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
                onPressed: saving ? null : () => Navigator.of(ctx).pop(null),
                child: Text(l10n.commonCancelButton),
              ),
              TextButton(
                onPressed: saving || isCoOwner == initialIsCoOwner
                    ? null
                    : handleSave,
                child: saving
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      )
                    : Text(l10n.commonSaveButton),
              ),
            ],
          );
        },
      );
    },
  );
  return result;
}
