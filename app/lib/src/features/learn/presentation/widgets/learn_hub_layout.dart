import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/avatar_style_backdrop.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_fill_column.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_session_cards.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The ground of a plain hub card (the bins card, the Course's path card).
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
/// theory): today's lessons in one card (on the Course tab with its path), and the bins card, which fills what the screen leaves, down to the tab bar. Inside a [LearnHubScrollView] all of it shows in one view; on a screen
/// too short for the chart's minimum the hub grows and scrolls.
class LearnHubLayout extends StatelessWidget {
  const LearnHubLayout({
    super.key,
    this.header,
    required this.sessionCards,
    required this.chart,
    this.chartKey,
    this.chartAction,
    this.footer = const [],
  });

  /// Full width, above the lessons (the greeting).
  final Widget? header;

  /// Today's lessons in one card ([LearnHubSessionCards], or the Course's path card).
  final Widget sessionCards;

  /// The bins chart, filling the bins card.
  final Widget chart;

  /// On the chart (the app tour points at it).
  final Key? chartKey;

  /// In the bins card's top-right corner (the Learn tab's filters).
  final Widget? chartAction;

  /// Below the bins card (banners, the bottom gap).
  final List<Widget> footer;

  /// The bins chart fills what the screen leaves, however tall, down to [bottomGap] above the tab
  /// bar; on a screen too short it keeps this height and the hub scrolls.
  static const chartMinHeight = 220.0;

  /// Under the bins card, above the tab bar (the tabs' footers end with it).
  static const bottomGap = 8.0;

  static const binsCardKey = ValueKey<String>('learn-hub-bins-card');

  static Widget _row(Widget child, {double top = 0}) =>
      Padding(padding: EdgeInsets.fromLTRB(16, top, 16, 0), child: child);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final header = this.header;
    final chartAction = this.chartAction;
    final children = <Widget>[
      if (header != null) header,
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
      children: children,
    );
  }
}
