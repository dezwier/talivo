import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/utils/language_emoji.dart';
import 'package:archipelago/src/constants/api_config.dart';

/// Leaderboard entry for a user
class LeaderboardEntry {
  final User user;
  final int count;
  final int rank;

  LeaderboardEntry({
    required this.user,
    required this.count,
    required this.rank,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return LeaderboardEntry(
      user: User.fromJson(json['user'] as Map<String, dynamic>),
      count: json['count'] as int? ?? 0,
      rank: json['rank'] as int? ?? 0,
    );
  }
}

/// Widget for displaying a user in a leaderboard section
class UserLeaderboardItem extends StatelessWidget {
  final LeaderboardEntry entry;
  final String countLabel; // e.g., "cards" or "words"
  final VoidCallback onTap;
  final bool showRank; // Whether to show the rank (# counts)
  /// When set, used to format the count (e.g. seconds to "X min" / "X h"). Otherwise uses count + countLabel.
  final String Function(int count)? formatCount;

  const UserLeaderboardItem({
    super.key,
    required this.entry,
    required this.countLabel,
    required this.onTap,
    this.showRank = true,
    this.formatCount,
  });

  /// Get the full image URL from a relative path
  String _getImageUrl(String imageUrl) {
    if (imageUrl.startsWith('http://') || imageUrl.startsWith('https://')) {
      return imageUrl;
    } else {
      final cleanUrl = imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl;
      return '${ApiConfig.baseUrl}/$cleanUrl';
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = entry.user;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Row(
          children: [
            // Rank
            if (showRank)
              SizedBox(
                width: 40,
                child: Text(
                  '#${entry.rank}',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
                      ),
                ),
              ),
            // Avatar
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Theme.of(context).colorScheme.primaryContainer,
              ),
              child: user.imageUrl != null && user.imageUrl!.isNotEmpty
                  ? ClipOval(
                      child: Image.network(
                        _getImageUrl(user.imageUrl!),
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        cacheWidth: 80,
                        cacheHeight: 80,
                        filterQuality: FilterQuality.low,
                        errorBuilder: (context, error, stackTrace) {
                          return Icon(
                            Icons.person,
                            size: 40,
                            color: Theme.of(context).colorScheme.primary,
                          );
                        },
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            width: 40,
                            height: 40,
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
                      size: 40,
                      color: Theme.of(context).colorScheme.primary,
                    ),
            ),
            const SizedBox(width: 12),
            // User info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          user.fullName ?? user.username,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '@${user.username}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                      ),
                      const SizedBox(width: 8),
                      // Native language flag
                      Text(
                        LanguageEmoji.getEmoji(user.langNative),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (user.langLearning != null && user.langLearning!.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Text(
                          '→',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                              ),
                        ),
                        const SizedBox(width: 4),
                        // Learning language flag
                        Text(
                          LanguageEmoji.getEmoji(user.langLearning!),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            // Count (show if countLabel is provided or formatCount is set)
            if (formatCount != null)
              Text(
                formatCount!(entry.count),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              )
            else if (countLabel.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${entry.count}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    countLabel,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
