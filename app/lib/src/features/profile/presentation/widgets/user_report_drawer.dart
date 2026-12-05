import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/report_content_drawer.dart';
import 'package:archipelago/src/features/profile/data/user_relationship_service.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Report another user, optionally blocking them too. [onClose] gets whether they were blocked.
Future<void> showUserReportDrawer(
  BuildContext context, {
  required User targetUser,
  required void Function(bool blockedUser) onClose,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final result = await showAppReportSheet(
    context,
    targetType: 'user',
    targetId: targetUser.id,
    strings: reportStrings(l10n, title: 'Report user'),
    subtitle: '@${targetUser.username}',
    allowScreenshot: false,
    option: 'Also block this user',
    optionHint:
        'Blocking prevents this user from sending you sharing requests for cards and topic islands.',
  );
  var blocked = false;
  if (result != null && result.option) {
    try {
      await UserRelationshipService.api.block(targetUser.id);
      blocked = true;
    } catch (e) {
      if (context.mounted) AppSnackbar.showError(context, e.toString());
    }
  }
  onClose(blocked);
}
