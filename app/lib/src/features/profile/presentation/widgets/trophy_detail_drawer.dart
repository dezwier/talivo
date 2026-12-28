import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophy_art.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:lfd_account/lfd_account.dart' show LfdAvatar;
import 'package:archipelago/src/constants/app_colors.dart';

/// Shows a bottom sheet with trophy in full size, what it was won in (learning or graduating, in
/// which subject and language), owner, count, and achieved dates.
void showTrophyDetailDrawer(
  BuildContext context, {
  required List<Trophy> group,
  required User owner,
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
        scrollController: scrollController,
      ),
    ),
  );
}

class TrophyDetailDrawer extends StatelessWidget {
  final List<Trophy> group;
  final User owner;
  final ScrollController scrollController;

  const TrophyDetailDrawer({
    super.key,
    required this.group,
    required this.owner,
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
    final imageSize = _imageSizeForPeriod(periodType);
    final l10n = AppLocalizations.of(context)!;
    final categoryLabel = switch (category) {
      'learn' => l10n.leaderboardLeaderboardLearning,
      'graduate' => l10n.leaderboardLeaderboardGraduated,
      _ => '${category[0].toUpperCase()}${category.substring(1)}',
    };
    final subjectLabel = switch (StudyMode.fromSubject(first.subject)) {
      StudyMode.symbols => l10n.studyModeSymbols,
      StudyMode.vocabulary => l10n.studyModeVocabulary,
      StudyMode.phrases => l10n.studyModePhrases,
      StudyMode.theory => l10n.studyModeTheory,
    };
    final categoryTitle = TrophyArt.isLayered(category) ? '$categoryLabel · $subjectLabel' : categoryLabel;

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
                  child: TrophyArt.of(first, height: imageSize),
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
                    LfdAvatar(id: owner.avatar, seed: owner.id, size: 40),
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
}
