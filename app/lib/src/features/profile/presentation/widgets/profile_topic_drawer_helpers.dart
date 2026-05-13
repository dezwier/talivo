import 'package:flutter/material.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart'
    show showUserProfileDrawer;

String? resolveCreatorImageUrl(String? imageUrl) {
  if (imageUrl == null || imageUrl.isEmpty) return null;
  if (imageUrl.startsWith('file://')) return null;
  if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
    return imageUrl;
  }
  final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
  return '${ApiConfig.baseUrl}/$cleanUrl';
}

VoidCallback? removeSharedTopicCallback({
  required Topic topic,
  required VoidCallback onRemoveSharedTopic,
  required int currentUserId,
}) {
  if (topic.visibility != 'private' || topic.userShared != true) return null;
  if (topic.userIsFirstTopicOwner == true) return null;
  if (topic.userIsFirstTopicOwner == false) return onRemoveSharedTopic;
  return topic.createdByUserId != currentUserId ? onRemoveSharedTopic : null;
}

void openTopicCreatorProfile({
  required BuildContext context,
  required Topic? currentTopic,
  required User currentUser,
}) {
  final creatorUser = currentTopic?.createdByUser;
  if (creatorUser != null) {
    showUserProfileDrawer(
      context: context,
      viewedUser: creatorUser,
      currentUser: currentUser,
    );
    return;
  }
  if (currentTopic?.createdByUserId == currentUser.id) {
    showUserProfileDrawer(
      context: context,
      viewedUser: currentUser,
      currentUser: currentUser,
    );
    return;
  }
  AppSnackbar.showError(
    context,
    AppLocalizations.of(context)!.profileErrorCheckingUsername,
  );
}
