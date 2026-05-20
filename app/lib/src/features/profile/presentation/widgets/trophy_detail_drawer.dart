import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/constants/app_colors.dart';

/// Shows a bottom sheet with trophy in full size, language (with flag), owner, count, and achieved dates.
void showTrophyDetailDrawer(
  BuildContext context, {
  required List<Trophy> group,
  required User owner,
  required String Function(String category, String periodType) assetNameFor,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => TrophyDetailDrawer(
        group: group,
        owner: owner,
        assetNameFor: assetNameFor,
        scrollController: scrollController,
      ),
    ),
  );
}

class TrophyDetailDrawer extends StatelessWidget {
  final List<Trophy> group;
  final User owner;
  final String Function(String category, String periodType) assetNameFor;
  final ScrollController scrollController;

  const TrophyDetailDrawer({
    super.key,
    required this.group,
    required this.owner,
    required this.assetNameFor,
    required this.scrollController,
  });

  static double _imageSizeForPeriod(String periodType) {
    switch (periodType) {
      case 'year':
        return 450;
      case 'month':
        return 320;
      case 'week':
      default:
        return 280;
    }
  }

  static String _formatPeriodStart(String periodType, String periodStart) {
    DateTime? d;
    try {
      d = DateTime.parse(periodStart);
    } catch (_) {
      return periodStart;
    }
    switch (periodType) {
      case 'year':
        return DateFormat('y').format(d);
      case 'month':
        return DateFormat('MMM y').format(d);
      case 'week':
      default:
        return 'Week of ${DateFormat('d MMM y').format(d)}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = group.first;
    final category = first.category;
    final periodType = first.periodType;
    final langCode = first.languageCode;
    final langLabel = langCode != null && langCode.isNotEmpty
        ? getLanguageDisplayName(
            context,
            Language(
              code: langCode,
              name: langCode,
              hasGender: false,
              hasMultipleArticles: false,
              hasTts: false,
            ),
          )
        : 'All';
    final count = group.length;
    final sortedByDate = List<Trophy>.from(group)
      ..sort((a, b) => b.periodStart.compareTo(a.periodStart));
    final assetName = assetNameFor(category, periodType);
    final imageSize = _imageSizeForPeriod(periodType);
    final categoryTitle = '${category[0].toUpperCase()}${category.substring(1)} Trophy';

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Text(
                  categoryTitle,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: [
                Center(
                  child: Image.asset(
                    assetName,
                    width: imageSize,
                    height: imageSize,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => Icon(
                      Icons.emoji_events_outlined,
                      size: imageSize,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (langCode != null && langCode.isNotEmpty)
                      LanguageFlagWidget(languageCode: langCode, size: 24),
                    if (langCode != null && langCode.isNotEmpty) const SizedBox(width: 8),
                    Text(
                      langLabel,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      backgroundImage: _avatarImageUrl(owner.imageUrl),
                      child: owner.imageUrl == null || owner.imageUrl!.isEmpty
                          ? Text(
                              ((owner.fullName ?? owner.username)).isNotEmpty
                                  ? (owner.fullName ?? owner.username)[0].toUpperCase()
                                  : '?',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      owner.fullName ?? owner.username,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    if (count >= 2) ...[
                      const SizedBox(width: 8),
                      Text(
                        '· $count',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ],
                ),
                if (sortedByDate.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Center(
                    child: Column(
                      children: [
                        Text(
                          'Achieved',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                        const SizedBox(height: 8),
                        ...sortedByDate.map((t) => Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                _formatPeriodStart(t.periodType, t.periodStart),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                    ),
                              ),
                            )),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static ImageProvider? _avatarImageUrl(String? imageUrl) {
    if (imageUrl == null || imageUrl.isEmpty) return null;
    final url = imageUrl.startsWith('http')
        ? imageUrl
        : '${ApiConfig.baseUrl}/${imageUrl.startsWith('/') ? imageUrl.substring(1) : imageUrl}';
    return NetworkImage(url);
  }
}
