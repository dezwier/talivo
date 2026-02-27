import 'package:flutter/material.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Inner content for trophies: title + loading/empty/wrap of chips.
/// Used inside [TrophiesCard] or inside the summary card.
/// When [trophyOwner] and [onTrophyGroupTap] are set, tapping a chip opens the trophy detail drawer.
class TrophiesContent extends StatelessWidget {
  final List<Trophy> trophies;
  final bool isLoading;
  final User? trophyOwner;
  final void Function(BuildContext context, List<Trophy> group, User owner)? onTrophyGroupTap;

  const TrophiesContent({
    super.key,
    required this.trophies,
    this.isLoading = false,
    this.trophyOwner,
    this.onTrophyGroupTap,
  });

  static const _periodOrder = ['year', 'month', 'week'];
  static const _categoryOrder = ['graduate', 'learn', 'write'];

  static int _groupSortKey(List<Trophy> group) {
    final first = group.first;
    final p = _periodOrder.indexOf(first.periodType);
    final c = _categoryOrder.indexOf(first.category);
    return (p < 0 ? 99 : p) * 10 + (c < 0 ? 99 : c);
  }

  static List<List<Trophy>> _groupTrophies(List<Trophy> list) {
    final map = <String, List<Trophy>>{};
    for (final t in list) {
      final lang = t.languageCode ?? '';
      final key = '${lang}_${t.category}_${t.periodType}';
      map.putIfAbsent(key, () => []).add(t);
    }
    final groups = map.values.toList();
    groups.sort((a, b) => _groupSortKey(a).compareTo(_groupSortKey(b)));
    return groups;
  }

  static String _assetName(String category, String periodType) =>
      'assets/images/trophies/${category}_$periodType.png';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24.0),
              child: CircularProgressIndicator(),
            ),
          )
        else if (trophies.isEmpty)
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
          Wrap(
            spacing: 2,
            runSpacing: 6,
            children: _groupTrophies(trophies).map((group) {
              return _TrophyGroupChip(
                group: group,
                assetNameFor: _assetName,
                owner: trophyOwner,
                onTap: trophyOwner != null && onTrophyGroupTap != null
                    ? () => onTrophyGroupTap!(context, group, trophyOwner!)
                    : null,
              );
            }).toList(),
          ),
      ],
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
  static const double _sizeMonth = 80;
  static const double _sizeYear = 110;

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
    final langLabel = langCode != null && langCode.isNotEmpty
        ? getLanguageDisplayName(context, Language(code: langCode, name: langCode))
        : 'All';
    final count = group.length;
    final overlayText = count >= 2 ? '$langLabel · $count' : langLabel;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          constraints: BoxConstraints(maxWidth: size, maxHeight: size),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(size * 0.2),
          ),
          child: Image.asset(
            assetNameFor(first.category, first.periodType),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(Icons.emoji_events_outlined, size: size, color: Theme.of(context).colorScheme.primary),
          ),
        ),
        Text(
          overlayText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w400,
            color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            fontSize: (size * 0.14).clamp(10.0, 12.0),
          ),
        ),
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
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                  child: content,
                ),
              ),
            )
          : content,
    );
  }
}
