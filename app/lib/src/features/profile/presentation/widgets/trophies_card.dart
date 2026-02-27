import 'package:flutter/material.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Card showing user trophies: grouped by period + language, with count and language badges.
/// Sort: longer period first (year, month, week), then category (graduate, learn, write).
class TrophiesCard extends StatelessWidget {
  final List<Trophy> trophies;
  final bool isLoading;
  final double horizontalMargin;

  const TrophiesCard({
    super.key,
    required this.trophies,
    this.isLoading = false,
    this.horizontalMargin = 16.0,
  });

  static const _periodOrder = ['year', 'month', 'week'];
  static const _categoryOrder = ['graduate', 'learn', 'write'];

  static int _sortKey(Trophy t) {
    final p = _periodOrder.indexOf(t.periodType);
    final c = _categoryOrder.indexOf(t.category);
    return (p < 0 ? 99 : p) * 10 + (c < 0 ? 99 : c);
  }

  /// Group by (periodType, periodStart, languageCode).
  static List<List<Trophy>> _groupTrophies(List<Trophy> list) {
    final sorted = List<Trophy>.from(list)
      ..sort((a, b) {
        final ka = _sortKey(a);
        final kb = _sortKey(b);
        if (ka != kb) return ka.compareTo(kb);
        return b.periodStart.compareTo(a.periodStart);
      });
    final groups = <List<Trophy>>[];
    List<Trophy>? current;
    for (final t in sorted) {
      if (current == null ||
          current.first.periodType != t.periodType ||
          current.first.periodStart != t.periodStart ||
          current.first.languageCode != t.languageCode) {
        current = [t];
        groups.add(current);
      } else {
        current.add(t);
      }
    }
    return groups;
  }

  static String _assetName(String category, String periodType) =>
      'assets/images/trophies/${category}_$periodType.png';

  @override
  Widget build(BuildContext context) {
    return Container(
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppLocalizations.of(context)!.profileTrophies,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),
            if (isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24.0),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (trophies.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16.0),
                child: Text(
                  AppLocalizations.of(context)!.profileTrophiesEmpty,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _groupTrophies(trophies).map((group) {
                  return _TrophyGroupChip(
                    group: group,
                    assetNameFor: _assetName,
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class _TrophyGroupChip extends StatelessWidget {
  final List<Trophy> group;
  final String Function(String category, String periodType) assetNameFor;

  const _TrophyGroupChip({
    required this.group,
    required this.assetNameFor,
  });

  @override
  Widget build(BuildContext context) {
    final first = group.first;
    final periodLabel = _periodLabel(first.periodType, first.periodStart);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...group.map((t) {
            final path = assetNameFor(t.category, t.periodType);
            return Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Image.asset(
                path,
                width: 32,
                height: 32,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(Icons.emoji_events_outlined, size: 32, color: Theme.of(context).colorScheme.primary),
              ),
            );
          }),
          const SizedBox(width: 6),
          if (group.length >= 2)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${group.length}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
              ),
            ),
          if (group.length >= 2) const SizedBox(width: 6),
          if (first.languageCode != null && first.languageCode!.isNotEmpty)
            LanguageFlagWidget(languageCode: first.languageCode!, size: 20),
          if (first.languageCode == null || first.languageCode!.isEmpty)
            Icon(Icons.public, size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            periodLabel,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  static String _periodLabel(String periodType, String periodStart) {
    try {
      final d = DateTime.parse(periodStart);
      switch (periodType) {
        case 'year':
          return '${d.year}';
        case 'month':
          const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
          return '${months[d.month - 1]} ${d.year}';
        case 'week':
          return '${d.year}-W${((d.day + 6) / 7).ceil().clamp(1, 53)}';
        default:
          return periodStart;
      }
    } catch (_) {
      return periodStart;
    }
  }
}
