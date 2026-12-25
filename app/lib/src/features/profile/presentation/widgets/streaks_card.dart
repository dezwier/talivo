import 'package:flutter/material.dart';

import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/shared/domain/streaks.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A user's streaks on their profile: the days in a row they are on, their longest such run,
/// and their longest run of right answers. Reads them itself; shows nothing when it cannot.
class StreaksCard extends StatefulWidget {
  const StreaksCard({
    super.key,
    required this.userId,
    this.public = false,
    this.horizontalMargin = 0,
    this.load,
  });

  final int userId;

  /// Someone else's profile: read without signing in as them.
  final bool public;
  final double horizontalMargin;

  /// Reads the streaks; the API by default. Replaced in tests.
  final Future<Streaks> Function()? load;

  static const cardKey = 'streaks-card';
  static const dayCurrentKey = 'streak-day-current';
  static const dayBestKey = 'streak-day-best';
  static const answerBestKey = 'streak-answer-best';

  @override
  State<StreaksCard> createState() => _StreaksCardState();
}

class _StreaksCardState extends State<StreaksCard> {
  Streaks? _streaks;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant StreaksCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId || oldWidget.public != widget.public) {
      _streaks = null;
      _load();
    }
  }

  Future<void> _load() async {
    final userId = widget.userId;
    try {
      final streaks =
          await (widget.load ?? () => UserService.getStreaks(userId, public: widget.public))();
      if (!mounted || userId != widget.userId) return;
      setState(() {
        _streaks = streaks;
        _failed = false;
      });
    } catch (_) {
      if (mounted && userId == widget.userId) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final streaks = _streaks;
    if (streaks == null && _failed) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // A streak that today has not been added to yet still stands, but ends tonight.
    final atRisk = streaks != null && streaks.dayStreak > 0 && !streaks.practicedToday;
    final caption = streaks == null
        ? ''
        : atRisk && !widget.public
            ? l10n.streakKeepToday
            : l10n.streakDayRule(streaks.dayStreakMinutes);
    return Container(
      key: const ValueKey<String>(StreaksCard.cardKey),
      margin: EdgeInsets.symmetric(horizontal: widget.horizontalMargin),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.2), width: 1),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Stat(
                    valueKey: StreaksCard.dayCurrentKey,
                    icon: '🔥',
                    faded: streaks == null || streaks.dayStreak == 0 || atRisk,
                    value: streaks == null ? null : l10n.streakDays(streaks.dayStreak),
                    label: l10n.streakDayCurrent,
                  ),
                ),
                Expanded(
                  child: _Stat(
                    valueKey: StreaksCard.dayBestKey,
                    icon: '📅',
                    faded: streaks == null || streaks.dayStreakBest == 0,
                    value: streaks == null ? null : l10n.streakDays(streaks.dayStreakBest),
                    label: l10n.streakDayBest,
                  ),
                ),
                Expanded(
                  child: _Stat(
                    valueKey: StreaksCard.answerBestKey,
                    icon: '🎯',
                    faded: streaks == null || streaks.answerStreakBest == 0,
                    value: streaks?.answerStreakBest.toString(),
                    label: l10n.streakAnswerBest,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: atRisk && !widget.public
                    ? Colors.deepOrange.shade300
                    : scheme.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One number of the card: its sign, the value (a dash while loading) and what it is.
class _Stat extends StatelessWidget {
  const _Stat({
    required this.valueKey,
    required this.icon,
    required this.value,
    required this.label,
    required this.faded,
  });

  final String valueKey;
  final String icon;
  final String? value;
  final String label;
  final bool faded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Opacity(opacity: faded ? 0.35 : 1, child: Text(icon, style: const TextStyle(fontSize: 22))),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value ?? '–',
              key: ValueKey<String>(valueKey),
              maxLines: 1,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurface.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
  }
}
