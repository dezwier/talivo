import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Inner content for trophies: title + loading/empty/wrap of chips.
/// Used inside [TrophiesCard] or inside the summary card.
/// When [trophyOwner] and [onTrophyGroupTap] are set, tapping a chip opens the trophy detail drawer.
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

  // Sort by visual size first so larger trophies (yearly) appear first.
  static int _groupSortKey(List<Trophy> group) {
    final first = group.first;
    final p = _periodOrder.indexOf(first.periodType);
    final c = _categoryOrder.indexOf(first.category);
    return (p < 0 ? 99 : p) * 10 + (c < 0 ? 99 : c);
  }

  static int _languageSortKey(
      List<Trophy> group, Map<String, int> languageIndexes) {
    final code = group.first.languageCode ?? '';
    return languageIndexes[code] ?? 9999;
  }

  static List<List<Trophy>> _groupTrophies(
      List<Trophy> list, List<String> languageOrder) {
    final map = <String, List<Trophy>>{};
    for (final t in list) {
      if (t.category == 'write') continue;
      final lang = t.languageCode ?? '';
      final key = '${lang}_${t.category}_${t.periodType}';
      map.putIfAbsent(key, () => []).add(t);
    }
    final languageIndexes = <String, int>{
      for (int i = 0; i < languageOrder.length; i++) languageOrder[i]: i,
    };
    final groups = map.values.toList();
    groups.sort((a, b) {
      final languageCmp = _languageSortKey(a, languageIndexes).compareTo(
        _languageSortKey(b, languageIndexes),
      );
      if (languageCmp != 0) return languageCmp;

      final groupCmp = _groupSortKey(a).compareTo(_groupSortKey(b));
      if (groupCmp != 0) return groupCmp;

      final aLang = a.first.languageCode ?? '';
      final bLang = b.first.languageCode ?? '';
      return aLang.compareTo(bLang);
    });
    return groups;
  }

  static String _assetName(String category, String periodType) =>
      'assets/images/trophies/${category}_$periodType.png';

  /// Height needed for the scroll area based on largest trophy present.
  static double _heightForTrophies(
      List<Trophy> trophies, List<String> languageOrder) {
    if (trophies.isEmpty) return 0;
    const sizeWeek = 60.0, sizeMonth = 75.0, sizeYear = 100.0;
    double maxSize = 0;
    for (final group in _groupTrophies(trophies, languageOrder)) {
      final p = group.first.periodType;
      final s = p == 'year' ? sizeYear : (p == 'month' ? sizeMonth : sizeWeek);
      if (s > maxSize) maxSize = s;
    }
    return maxSize + 4 + 20; // image + spacing + label row
  }

  @override
  Widget build(BuildContext context) {
    final visibleTrophies =
        trophies.where((t) => t.category != 'write').toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isLoading)
          const _TrophiesPlaceholderRow()
        else if (visibleTrophies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Text(
              AppLocalizations.of(context)!.profileTrophiesEmpty,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          )
        else
          SizedBox(
            height: _heightForTrophies(visibleTrophies, languageOrder),
            width: double.infinity,
            child: Stack(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.hardEdge,
                  padding: const EdgeInsets.only(right: 24),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: _groupTrophies(visibleTrophies, languageOrder)
                        .map((group) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 0.0),
                        child: _TrophyGroupChip(
                          group: group,
                          assetNameFor: _assetName,
                          owner: trophyOwner,
                          onTap: trophyOwner != null && onTrophyGroupTap != null
                              ? () => onTrophyGroupTap!(
                                  context, group, trophyOwner!)
                              : null,
                        ),
                      );
                    }).toList(),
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
                            Theme.of(context)
                                .colorScheme
                                .surface
                                .withValues(alpha: 0),
                            Theme.of(context).colorScheme.surface,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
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

class _TrophyGroupChip extends StatelessWidget {
  final List<Trophy> group;
  final String Function(String category, String periodType) assetNameFor;
  final User? owner;
  final VoidCallback? onTap;

  const _TrophyGroupChip({
    required this.group,
    required this.assetNameFor,
    this.owner,
    this.onTap,
  });

  static const double _sizeWeek = 60;
  static const double _sizeMonth = 75;
  static const double _sizeYear = 100;

  static double _sizeForPeriod(String periodType) {
    switch (periodType) {
      case 'year':
        return _sizeYear;
      case 'month':
        return _sizeMonth;
      case 'week':
      default:
        return _sizeWeek;
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = group.first;
    final size = _sizeForPeriod(first.periodType);
    final langCode = first.languageCode;
    final count = group.length;
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w400,
          color: Theme.of(context)
              .colorScheme
              .onSurfaceVariant
              .withValues(alpha: 0.6),
          fontSize: (size * 0.14).clamp(10.0, 12.0),
        );
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (count >= 2) ...[
          Text('$count', style: labelStyle),
          const SizedBox(width: 4),
        ],
        if (langCode != null && langCode.isNotEmpty)
          LanguageFlagWidget(languageCode: langCode, size: 14)
        else
          Icon(Icons.public,
              size: 14,
              color: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant
                  .withValues(alpha: 0.6)),
      ],
    );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          constraints: BoxConstraints(maxWidth: size, maxHeight: size),
          decoration: BoxDecoration(
            color: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(size * 0.2),
          ),
          child: Image.asset(
            assetNameFor(first.category, first.periodType),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(Icons.emoji_events_outlined,
                size: size, color: Theme.of(context).colorScheme.primary),
          ),
        ),
        const SizedBox(height: 4),
        label,
      ],
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: size),
      child: onTap != null
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(size * 0.2),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                  child: content,
                ),
              ),
            )
          : content,
    );
  }
}
