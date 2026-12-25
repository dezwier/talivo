import 'package:flutter/material.dart';

import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/shared/domain/streaks.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A user's streaks on their profile: the days in a row they are on and their longest such run,
/// then the right answers in a row they are on and their longest such run. Reads them itself;
/// shows nothing when it cannot.
class StreaksCard extends StatefulWidget {
  const StreaksCard({
    super.key,
    required this.userId,
    this.public = false,
    this.horizontalMargin = 0,
    this.revision,
    this.load,
  });

  final int userId;

  /// Someone else's profile: read without signing in as them.
  final bool public;
  final double horizontalMargin;

  /// What the profile last read (its statistics): when it changes (a lesson was recorded, the
  /// profile was pulled down) the streaks are read again, the old ones showing until then.
  final Object? revision;

  /// Reads the streaks; the API by default. Replaced in tests.
  final Future<Streaks> Function()? load;

  static const cardKey = 'streaks-card';
  static const dayCurrentKey = 'streak-day-current';
  static const dayBestKey = 'streak-day-best';
  static const answerCurrentKey = 'streak-answer-current';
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
    if (oldWidget.userId != widget.userId ||
        oldWidget.public != widget.public) {
      _streaks = null;
      _load();
    } else if (oldWidget.revision != widget.revision) {
      _load();
    }
  }

  Future<void> _load() async {
    final userId = widget.userId;
    try {
      final streaks = await (widget.load ??
          () => UserService.getStreaks(userId, public: widget.public))();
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
    // A streak that today has not been added to yet still stands, but ends tonight.
    final atRisk =
        streaks != null && streaks.dayStreak > 0 && !streaks.practicedToday;
    final nudge = atRisk && !widget.public;
    // Two cards side by side, one per streak.
    return Padding(
      key: const ValueKey<String>(StreaksCard.cardKey),
      padding: EdgeInsets.symmetric(horizontal: widget.horizontalMargin),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _StreakTile(
                    icon: '🔥',
                    tint: Colors.deepOrange,
                    faded: streaks == null || streaks.dayStreak == 0 || atRisk,
                    currentKey: StreaksCard.dayCurrentKey,
                    current: streaks == null
                        ? null
                        : l10n.streakDays(streaks.dayStreak),
                    label: l10n.streakDayCurrent,
                    bestKey: StreaksCard.dayBestKey,
                    best: streaks == null
                        ? null
                        : l10n.streakDays(streaks.dayStreakBest),
                    bestLabel: l10n.streakLongest,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StreakTile(
                    icon: '🎯',
                    tint: Colors.teal,
                    faded: streaks == null || streaks.answerStreak == 0,
                    currentKey: StreaksCard.answerCurrentKey,
                    current: streaks?.answerStreak.toString(),
                    label: l10n.streakAnswerCurrent,
                    bestKey: StreaksCard.answerBestKey,
                    best: streaks?.answerStreakBest.toString(),
                    bestLabel: l10n.streakLongest,
                  ),
                ),
              ],
            ),
          ),
          if (nudge) ...[
            const SizedBox(height: 8),
            Text(
              l10n.streakKeepToday,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: Colors.deepOrange.shade300),
            ),
          ],
        ],
      ),
    );
  }
}

/// One streak of the card: its sign, the run the user is on (a dash while loading) and what it
/// is, and under a line their longest such run.
class _StreakTile extends StatelessWidget {
  const _StreakTile({
    required this.icon,
    required this.tint,
    required this.faded,
    required this.currentKey,
    required this.current,
    required this.label,
    required this.bestKey,
    required this.best,
    required this.bestLabel,
  });

  final String icon;
  final Color tint;

  /// No run to show (none yet, or one that ends tonight): the sign is dimmed.
  final bool faded;
  final String currentKey;
  final String? current;
  final String label;
  final String bestKey;
  final String? best;
  final String bestLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onSurface.withValues(alpha: 0.6);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            tint.withValues(alpha: faded ? 0.04 : 0.09), scheme.surface),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tint.withValues(alpha: faded ? 0.10 : 0.22)),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tint.withValues(alpha: faded ? 0.08 : 0.18),
                ),
                child: Opacity(
                  opacity: faded ? 0.35 : 1,
                  child: Text(icon, style: const TextStyle(fontSize: 20)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        current ?? '–',
                        key: ValueKey<String>(currentKey),
                        maxLines: 1,
                        style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800, height: 1.1),
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, thickness: 1, color: tint.withValues(alpha: 0.15)),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.emoji_events_outlined, size: 14, color: muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  bestLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(color: muted),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                best ?? '–',
                key: ValueKey<String>(bestKey),
                maxLines: 1,
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
