import 'package:flutter/material.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophy_art.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Inner content for trophies: loading, empty, or one row of cups, all subjects together (each
/// cup's emblem says its subject).
/// Used inside [TrophiesCard] or inside the summary card.
/// When [trophyOwner] and [onTrophyGroupTap] are set, tapping a cup opens the trophy detail drawer.
class TrophiesContent extends StatelessWidget {
  final List<Trophy> trophies;
  final bool isLoading;
  final List<String> languageOrder;
  final User? trophyOwner;
  final void Function(BuildContext context, List<Trophy> group, User owner)?
      onTrophyGroupTap;

  const TrophiesContent({
    super.key,
    required this.trophies,
    this.isLoading = false,
    this.languageOrder = const [],
    this.trophyOwner,
    this.onTrophyGroupTap,
  });

  static const _periodOrder = ['year', 'month', 'week'];
  static const _categoryOrder = ['graduate', 'learn'];

  static int _indexIn(List<String> order, String value) {
    final i = order.indexOf(value);
    return i < 0 ? order.length : i;
  }

  /// The cups, a group per language, subject, category and period: the longest period first
  /// (the largest cup), then the user's language order, then graduated before learned, then the
  /// subjects as the app's switch orders them.
  static List<List<Trophy>> _groupTrophies(
      Iterable<Trophy> list, List<String> languageOrder) {
    final subjectOrder = [for (final mode in StudyMode.values) mode.subject];
    final groups = Trophy.grouped(list);
    groups.sort((a, b) {
      final x = a.first, y = b.first;
      final xLang = x.languageCode ?? '', yLang = y.languageCode ?? '';
      for (final cmp in [
        _indexIn(_periodOrder, x.periodType)
            .compareTo(_indexIn(_periodOrder, y.periodType)),
        _indexIn(languageOrder, xLang).compareTo(_indexIn(languageOrder, yLang)),
        xLang.compareTo(yLang),
        _indexIn(_categoryOrder, x.category)
            .compareTo(_indexIn(_categoryOrder, y.category)),
        _indexIn(subjectOrder, x.subject)
            .compareTo(_indexIn(subjectOrder, y.subject)),
      ]) {
        if (cmp != 0) return cmp;
      }
      return 0;
    });
    return groups;
  }

  /// Room above a row's cups for their glow.
  static const double _rowTop = 8;

  /// Height of a row of cups: its largest cup and the room above it.
  static double _heightForGroups(List<List<Trophy>> groups) {
    double maxHeight = 0;
    for (final group in groups) {
      final h = _TrophyGroupChip.heightForPeriod(group.first.periodType);
      if (h > maxHeight) maxHeight = h;
    }
    return maxHeight + _rowTop;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final visibleTrophies =
        trophies.where((t) => t.category != 'write').toList();
    final groups = _groupTrophies(visibleTrophies, languageOrder);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isLoading)
          const _TrophiesPlaceholderRow()
        else if (visibleTrophies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Text(
              l10n.profileTrophiesEmpty,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          )
        else
          _buildRow(context, groups),
      ],
    );
  }

  /// The cups, side by side and scrolling sideways, fading out at the right edge.
  Widget _buildRow(BuildContext context, List<List<Trophy>> groups) {
    return SizedBox(
      height: _heightForGroups(groups),
      width: double.infinity,
      child: Stack(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.hardEdge,
            padding: const EdgeInsets.only(top: _rowTop, right: 24),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (index, group) in groups.indexed) ...[
                  if (index > 0) const SizedBox(width: 10),
                  _TrophyGroupChip(
                    group: group,
                    onTap: trophyOwner != null && onTrophyGroupTap != null
                        ? () => onTrophyGroupTap!(context, group, trophyOwner!)
                        : null,
                  ),
                ],
              ],
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            width: 16,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Theme.of(context).colorScheme.surface.withValues(alpha: 0),
                      Theme.of(context).colorScheme.surface,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrophiesPlaceholderRow extends StatelessWidget {
  const _TrophiesPlaceholderRow();

  static const double _chipSize = 60;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _chipSize + 4 + 20,
      width: double.infinity,
      child: Row(
        children: [
          for (int i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ProfileInPlacePlaceholder(
                  width: _chipSize,
                  height: _chipSize,
                  borderRadius: BorderRadius.circular(_chipSize * 0.2),
                ),
                const SizedBox(height: 8),
                const ProfileInPlacePlaceholder(width: 28, height: 10),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Card showing user trophies (standalone card). For embedding in summary card, use [TrophiesContent].
class TrophiesCard extends StatelessWidget {
  final List<Trophy> trophies;
  final bool isLoading;
  final double horizontalMargin;

  const TrophiesCard({
    super.key,
    required this.trophies,
    this.isLoading = false,
    this.horizontalMargin = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: horizontalMargin),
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
        padding: const EdgeInsets.all(12.0),
        child: TrophiesContent(
          trophies: trophies,
          isLoading: isLoading,
        ),
      ),
    );
  }
}

/// One cup for a group of like trophies: the cup itself (its subject's emblem and its language's
/// flag are on it) and, for two or more, how many on a badge at its top corner.
class _TrophyGroupChip extends StatelessWidget {
  final List<Trophy> group;
  final VoidCallback? onTap;

  const _TrophyGroupChip({required this.group, this.onTap});

  /// The cup's own height: a longer period has a taller cup, a step at a time.
  static double heightForPeriod(String periodType) {
    switch (periodType) {
      case 'year':
        return 100;
      case 'month':
        return 84;
      case 'week':
      default:
        return 72;
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = group.first;
    final height = heightForPeriod(first.periodType);
    final count = group.length;
    final scheme = Theme.of(context).colorScheme;
    final content = Stack(
      clipBehavior: Clip.none,
      children: [
        TrophyArt.of(first, height: height, trimmed: true),
        if (count >= 2)
          Positioned(
            right: -8,
            top: -4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.outline.withValues(alpha: 0.25)),
              ),
              child: Text(
                '×$count',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface.withValues(alpha: 0.85),
                    ),
              ),
            ),
          ),
      ],
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: content,
      ),
    );
  }
}
