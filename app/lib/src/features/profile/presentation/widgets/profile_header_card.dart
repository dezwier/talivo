import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/summary_statistics_widget.dart';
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
      final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
      return '${ApiConfig.baseUrl}/$cleanUrl';
    }
  }

  @override
  Widget build(BuildContext context) {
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
                        : currentUser.imageUrl != null && currentUser.imageUrl!.isNotEmpty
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
                                      color: Theme.of(context).colorScheme.primary,
                                    );
                                  },
                                  loadingBuilder: (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Container(
                                      width: 48,
                                      height: 48,
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      child: Center(
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          value: loadingProgress.expectedTotalBytes != null
                                              ? loadingProgress.cumulativeBytesLoaded /
                                                  loadingProgress.expectedTotalBytes!
                                              : null,
                                        ),
                                      ),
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
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    currentUser.fullName ?? currentUser.username,
                                    style: Theme.of(context).textTheme.headlineSmall,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                LanguageFlagWidget(
                                  languageCode: currentUser.langNative,
                                  size: 24,
                                ),
                              ],
                            ),
                          ),
                          if (onAddFriendTap != null)
                            GestureDetector(
                              onTap: isAddFriendDisabled
                                  ? onAddFriendDisabledTap
                                  : onAddFriendTap,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: Icon(
                                  addFriendIcon,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(
                                    alpha: isAddFriendDisabled ? 0.3 : 0.6,
                                  ),
                                ),
                              ),
                            ),
                          if (onReportUserTap != null)
                            GestureDetector(
                              onTap: onReportUserTap,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: Icon(
                                  Icons.flag_outlined,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                          if (showSettingsButton && onSettingsTap != null)
                            GestureDetector(
                              onTap: onSettingsTap,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: Icon(
                                  Icons.settings,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                          if (showLogoutButton && onLogoutTap != null)
                            GestureDetector(
                              onTap: onLogoutTap,
                              child: Icon(
                                Icons.logout,
                                size: 20,
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '@${currentUser.username}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 40),
            // Summary statistics
            if (statsError != null && !isRefreshingStats && summaryStats == null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Error loading statistics',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    statsError!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                  ),
                  const SizedBox(height: 8),
                  if (onRetryStats != null)
                    TextButton(
                      onPressed: onRetryStats,
                      child: const Text('Retry'),
                    ),
                ],
              )
            else
              SummaryStatisticsWidget(
                summaryStats: summaryStats,
                learningLanguage: currentUser.langLearning,
              ),
              const SizedBox(height: 6),
            if (currentUser.isSubscriber) ...[
              const SizedBox(height: 14),
              const Divider(height: 1, thickness: 1),
              const SizedBox(height: 12),
              TrophiesContent(
                trophies: trophies,
                isLoading: isLoadingTrophies,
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

