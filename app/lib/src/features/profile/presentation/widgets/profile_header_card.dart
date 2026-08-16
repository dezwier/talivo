import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophies_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophy_detail_drawer.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/api_config.dart';

class ProfileHeaderCard extends StatelessWidget {
  final User currentUser;
  final SummaryStats? summaryStats;
  final String? statsError;
  final bool isRefreshingStats;
  final bool isUploadingImage;
  final VoidCallback onImageTap;
  final VoidCallback? onRetryStats;
  final VoidCallback? onSettingsTap;
  final VoidCallback? onLogoutTap;
  final double? horizontalMargin;
  final bool showSettingsButton;
  final bool showLogoutButton;
  final bool isReadOnly;
  final List<Trophy> trophies;
  final List<String> orderedLanguageCodes;
  final bool isLoadingTrophies;
  final VoidCallback? onAddFriendTap;
  final VoidCallback? onAddFriendDisabledTap;
  final VoidCallback? onReportUserTap;
  final bool isAddFriendDisabled;
  final IconData addFriendIcon;

  const ProfileHeaderCard({
    super.key,
    required this.currentUser,
    this.summaryStats,
    this.statsError,
    required this.isRefreshingStats,
    required this.isUploadingImage,
    required this.onImageTap,
    this.onRetryStats,
    this.onSettingsTap,
    this.onLogoutTap,
    this.horizontalMargin,
    this.showSettingsButton = true,
    this.showLogoutButton = true,
    this.isReadOnly = false,
    this.trophies = const [],
    this.orderedLanguageCodes = const [],
    this.isLoadingTrophies = false,
    this.onAddFriendTap,
    this.onAddFriendDisabledTap,
    this.onReportUserTap,
    this.isAddFriendDisabled = false,
    this.addFriendIcon = Icons.person_add_alt_1_outlined,
  });

  /// Get the full image URL from a relative path
  String _getImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    } else {
      // Otherwise, prepend the API base URL
      final cleanUrl =
          imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
      return '${ApiConfig.baseUrl}/$cleanUrl';
    }
  }

  Widget _buildActionBadgeIconButton({
    required BuildContext context,
    required IconData icon,
    required VoidCallback? onPressed,
    required Color color,
  }) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        icon: Icon(icon, size: 20, color: color),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 32,
        ),
        visualDensity: const VisualDensity(
          horizontal: 0,
          vertical: 0,
        ),
        onPressed: onPressed,
      ),
    );
  }

  Widget? _buildHeaderActionBadge(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final iconColor = onSurface.withValues(alpha: 0.6);
    final disabledIconColor = onSurface.withValues(alpha: 0.3);
    final badgeItems = <Widget>[];

    if (onAddFriendTap != null) {
      badgeItems.add(
        _buildActionBadgeIconButton(
          context: context,
          icon: addFriendIcon,
          onPressed:
              isAddFriendDisabled ? onAddFriendDisabledTap : onAddFriendTap,
          color: isAddFriendDisabled ? disabledIconColor : iconColor,
        ),
      );
    }
    if (onReportUserTap != null) {
      badgeItems.add(
        _buildActionBadgeIconButton(
          context: context,
          icon: Icons.flag_outlined,
          onPressed: onReportUserTap,
          color: iconColor,
        ),
      );
    }
    if (showSettingsButton && onSettingsTap != null) {
      badgeItems.add(
        _buildActionBadgeIconButton(
          context: context,
          icon: Icons.settings,
          onPressed: onSettingsTap,
          color: iconColor,
        ),
      );
    }
    if (showLogoutButton && onLogoutTap != null) {
      badgeItems.add(
        _buildActionBadgeIconButton(
          context: context,
          icon: Icons.logout,
          onPressed: onLogoutTap,
          color: iconColor,
        ),
      );
    }

    if (badgeItems.isEmpty) return null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: badgeItems,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actionBadge = _buildHeaderActionBadge(context);
    return Container(
      margin: EdgeInsets.symmetric(horizontal: horizontalMargin ?? 16.0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: (isReadOnly || isUploadingImage) ? null : onImageTap,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.primaryContainer,
                    ),
                    child: isUploadingImage
                        ? Padding(
                            padding: const EdgeInsets.all(12.0),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          )
                        : currentUser.imageUrl != null &&
                                currentUser.imageUrl!.isNotEmpty
                            ? ClipOval(
                                child: Image.network(
                                  _getImageUrl(currentUser.imageUrl!),
                                  width: 48,
                                  height: 48,
                                  fit: BoxFit.cover,
                                  cacheWidth: 96,
                                  cacheHeight: 96,
                                  filterQuality: FilterQuality.low,
                                  errorBuilder: (context, error, stackTrace) {
                                    return Icon(
                                      Icons.person,
                                      size: 48,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    );
                                  },
                                  loadingBuilder:
                                      (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return const SizedBox(
                                        width: 48, height: 48);
                                  },
                                  frameBuilder: (context, child, frame,
                                      wasSynchronouslyLoaded) {
                                    if (wasSynchronouslyLoaded) return child;
                                    return AnimatedOpacity(
                                      opacity: frame == null ? 0 : 1,
                                      duration:
                                          const Duration(milliseconds: 280),
                                      curve: Curves.easeOut,
                                      child: child,
                                    );
                                  },
                                ),
                              )
                            : Icon(
                                Icons.person,
                                size: 48,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              currentUser.fullName ?? currentUser.username,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                          ),
                          if (actionBadge != null) ...[
                            const SizedBox(width: 8),
                            actionBadge,
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: '@${currentUser.username}'),
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: LanguageFlagWidget(
                                  languageCode: currentUser.langNative,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (currentUser.isSubscriber) ...[
              const SizedBox(height: 12),
              TrophiesContent(
                trophies: trophies,
                isLoading: isLoadingTrophies,
                languageOrder: orderedLanguageCodes,
                trophyOwner: currentUser,
                onTrophyGroupTap: (context, group, owner) {
                  showTrophyDetailDrawer(
                    context,
                    group: group,
                    owner: owner,
                    assetNameFor: (category, periodType) =>
                        'assets/images/trophies/${category}_$periodType.png',
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
