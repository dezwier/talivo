import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_fill_column.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The ground of a hub card under the lessons (the bins card, the path strip).
BoxDecoration learnHubCardDecoration(ColorScheme colorScheme) => BoxDecoration(
      color: colorScheme.surface.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: colorScheme.outline.withValues(alpha: 0.2), width: 1),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.14),
          blurRadius: 14,
          spreadRadius: 0.5,
          offset: const Offset(0, 5),
        ),
      ],
    );

/// The hub of anything learned with cards in Leitner bins (the Learn tab's words, the Course tab's
/// theory): an optional path card on top (the Course path, with its New lesson), today's lessons,
/// and the bins card, which fills what the screen leaves. Inside a [LearnHubScrollView] all of it shows in one view; on a screen
/// too short for the chart's minimum the hub grows and scrolls.
class LearnHubLayout extends StatelessWidget {
  const LearnHubLayout({
    super.key,
    this.header,
    required this.sessionCards,
    this.strip,
    required this.chart,
    this.chartKey,
    this.chartAction,
    this.footer = const [],
  });

  /// Full width, above the lessons (the greeting).
  final Widget? header;

  /// Today's lessons ([LearnHubSessionCards]).
  final Widget sessionCards;

  /// Above the lessons, when there is one.
  final Widget? strip;

  /// The bins chart, filling the bins card.
  final Widget chart;

  /// On the chart (the app tour points at it).
  final Key? chartKey;

  /// In the bins card's top-right corner (the Learn tab's filters).
  final Widget? chartAction;

  /// Below the bins card (banners, the bottom gap).
  final List<Widget> footer;

  /// The bins chart fills what the screen leaves, within these heights.
  static const chartMinHeight = 220.0;
  static const chartMaxHeight = 520.0;

  static const binsCardKey = ValueKey<String>('learn-hub-bins-card');

  static Widget _row(Widget child, {double top = 0}) =>
      Padding(padding: EdgeInsets.fromLTRB(16, top, 16, 0), child: child);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final header = this.header;
    final strip = this.strip;
    final chartAction = this.chartAction;
    final children = <Widget>[
      if (header != null) header,
      if (strip != null) _row(strip, top: 16),
      _row(sessionCards, top: 16),
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
        child: Text(
          l10n.learnHubLearningBins,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ),
    ];
    final binsIndex = children.length;
    children
      ..add(_row(Container(
        key: binsCardKey,
        width: double.infinity,
        decoration: learnHubCardDecoration(colorScheme),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: const Opacity(opacity: 0.24, child: AvatarStyleBackdrop(seed: kLearnHubBinsArtSeed)),
              ),
            ),
            RepaintBoundary(key: chartKey, child: SizedBox.expand(child: chart)),
            if (chartAction != null) Positioned(top: 8, right: 8, child: chartAction),
          ],
        ),
      )))
      ..addAll(footer);
    return LearnHubFillColumn(
      flexIndex: binsIndex,
      flexMinHeight: chartMinHeight,
      flexMaxHeight: chartMaxHeight,
      children: children,
    );
  }
}
