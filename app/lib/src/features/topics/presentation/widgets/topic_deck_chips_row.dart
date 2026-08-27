import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shared topic-deck tile strip: header, optional leading tile, then one tile per deck.
/// One row by default; two rows when there are 4+ decks.
class TopicDeckChipsRow extends StatelessWidget {
  final List<Topic> topics;
  final Set<int> selectedTopicIds;
  final bool isLoading;
  final bool enabled;
  final Widget Function(double width, double height)? leadingBuilder;
  final ValueChanged<Topic> onTopicPressed;
  final ValueChanged<Topic>? onTopicLongPressed;
  final VoidCallback onManagePressed;

  static const double gap = 8;
  static const double minTileExtent = 102;
  static const double maxTileExtent = 204;
  static const double tileHeight = 46;
  static const double targetVisibleColumns = 2.15;
  static const double tileRadius = LearnHubTileChrome.radius;
  static const double iconSize = 22;
  static const double glyphSize = 32;
  static const double tilePadding = 8;
  static const double sectionInset = 16;
  static const double edgeFadeWidth = 16;
  static const int twoRowMinTopicCount = 4;

  /// Optional widgets placed immediately after the title (e.g. Filters).
  final List<Widget> titleActions;

  /// Optional key on the "Topic decks" header, used to scroll back to this row.
  final Key? titleKey;

  const TopicDeckChipsRow({
    super.key,
    required this.topics,
    required this.selectedTopicIds,
    required this.isLoading,
    required this.enabled,
    this.leadingBuilder,
    required this.onTopicPressed,
    this.onTopicLongPressed,
    required this.onManagePressed,
    this.titleActions = const [],
    this.titleKey,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    Widget headerRow() {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TopicDeckChipsRow.sectionInset,
        ),
        child: Row(
          key: titleKey,
          children: [
            Icon(
              Icons.school_outlined,
              size: 20,
              color: theme.colorScheme.onSurface,
            ),
            const SizedBox(width: 8),
            Text(
              l10n.navTopicIslands,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
            for (final action in titleActions) ...[
              action,
              const SizedBox(width: 8),
            ],
            HeaderChipButton(
              icon: Icons.tune,
              tooltip: l10n.commonManageButton,
              onPressed: enabled ? onManagePressed : null,
              muted: !enabled,
            ),
          ],
        ),
      );
    }

    final body = isLoading
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              headerRow(),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16.0),
                child: Center(
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 1.5),
                  ),
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              headerRow(),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final tileExtent = tileExtentFor(
                    constraints.maxWidth - sectionInset * 2,
                  );
                  const tileHeight = TopicDeckChipsRow.tileHeight;
                  final tiles = <Widget>[
                    if (leadingBuilder != null)
                      leadingBuilder!(tileExtent, tileHeight),
                    for (final topic in topics)
                      TopicDeckTile(
                        topic: topic,
                        selected: selectedTopicIds.contains(topic.id),
                        width: tileExtent,
                        height: tileHeight,
                        onPressed: () => onTopicPressed(topic),
                        onLongPressed: onTopicLongPressed == null
                            ? null
                            : () => onTopicLongPressed!(topic),
                      ),
                  ];
                  final rowCount = topics.length >= twoRowMinTopicCount ? 2 : 1;
                  final gridHeight =
                      rowCount * tileHeight + (rowCount - 1) * gap;
                  if (rowCount == 1) {
                    return SizedBox(
                      height: tileHeight,
                      child: _HorizontalEdgeFade(
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: TopicDeckChipsRow.sectionInset,
                          ),
                          itemCount: tiles.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: gap),
                          itemBuilder: (_, index) => tiles[index],
                        ),
                      ),
                    );
                  }
                  final columnCount = (tiles.length / rowCount).ceil();
                  final gridWidth =
                      columnCount * tileExtent + (columnCount - 1) * gap;
                  return SizedBox(
                    height: gridHeight,
                    child: _HorizontalEdgeFade(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: TopicDeckChipsRow.sectionInset,
                        ),
                        child: SizedBox(
                          width: gridWidth,
                          height: gridHeight,
                          child: Wrap(
                            direction: Axis.vertical,
                            spacing: gap,
                            runSpacing: gap,
                            children: tiles,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          );

    return _TopicDecksSectionCard(child: body);
  }

  static double tileExtentFor(double maxWidth) {
    if (!maxWidth.isFinite || maxWidth <= 0) {
      return minTileExtent;
    }
    final raw = (maxWidth - gap * (targetVisibleColumns.floor())) /
        targetVisibleColumns;
    return raw.clamp(minTileExtent, maxTileExtent);
  }
}

/// Same bordered surface card used for topic decks on Create and Cards.
class _TopicDecksSectionCard extends StatelessWidget {
  final Widget child;

  const _TopicDecksSectionCard({required this.child});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.2),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(
        vertical: TopicDeckChipsRow.sectionInset,
      ),
      child: child,
    );
  }
}

/// Soft left/right wash so tiles ease out at the card edges while scrolling.
class _HorizontalEdgeFade extends StatelessWidget {
  const _HorizontalEdgeFade({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surface;
    return Stack(
      children: [
        child,
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: TopicDeckChipsRow.edgeFadeWidth,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [color, color.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: TopicDeckChipsRow.edgeFadeWidth,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: [color, color.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class TopicDeckTile extends StatelessWidget {
  final Topic topic;
  final bool selected;
  final double width;
  final double height;
  final VoidCallback onPressed;
  final VoidCallback? onLongPressed;

  const TopicDeckTile({
    super.key,
    required this.topic,
    required this.selected,
    required this.width,
    required this.height,
    required this.onPressed,
    this.onLongPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tint = _tintForTopic(topic);
    final icon =
        topic.icon != null && topic.icon!.isNotEmpty ? topic.icon! : '📁';
    return TopicDeckBox(
      width: width,
      height: height,
      tint: tint,
      selected: selected,
      onPressed: onPressed,
      onLongPressed: onLongPressed,
      child: _TopicDeckRow(
        leading: _TopicDeckGlyph(
          emoji: icon,
          tint: tint,
          enabled: true,
        ),
        label: topic.name,
        selected: selected,
        tint: tint,
      ),
    );
  }
}

/// Solid deck tile used for "All" (and any other non-topic leading box).
class TopicDeckAllTile extends StatelessWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final double width;
  final double height;
  final VoidCallback onPressed;

  const TopicDeckAllTile({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.width,
    required this.height,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    const tint = LearnHubActionButton.createTint;
    return TopicDeckBox(
      width: width,
      height: height,
      tint: tint,
      selected: selected,
      onPressed: enabled ? onPressed : null,
      child: _TopicDeckRow(
        leading: _TopicDeckGlyph(
          icon: Icons.layers_outlined,
          tint: tint,
          enabled: enabled,
        ),
        label: label,
        selected: selected,
        tint: tint,
      ),
    );
  }
}

/// "New Deck" tile used on the create screen.
class TopicDeckNewTile extends StatelessWidget {
  final String label;
  final bool enabled;
  final double width;
  final double height;
  final VoidCallback onPressed;

  const TopicDeckNewTile({
    super.key,
    required this.label,
    required this.enabled,
    required this.width,
    required this.height,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    const tint = LearnHubActionButton.createTint;
    return TopicDeckBox(
      width: width,
      height: height,
      tint: tint,
      selected: false,
      onPressed: enabled ? onPressed : null,
      child: _TopicDeckRow(
        leading: _TopicDeckGlyph(
          icon: Icons.add,
          tint: tint,
          enabled: enabled,
        ),
        label: label,
        selected: false,
        tint: tint,
      ),
    );
  }
}

class TopicDeckBox extends StatelessWidget {
  final double width;
  final double height;
  final Color tint;
  final bool selected;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPressed;
  final Widget child;

  const TopicDeckBox({
    super.key,
    required this.width,
    required this.height,
    required this.tint,
    required this.selected,
    required this.child,
    this.onPressed,
    this.onLongPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final accent = LearnHubTileChrome.accent(tint);
    return SizedBox(
      width: width,
      height: height,
      child: LearnHubTileChrome.wrap(
        fill: LearnHubTileChrome.wash(
          tint,
          scheme.surface,
          enabled: enabled,
          disabledFill: scheme.surfaceContainerHighest,
          strength: 0.7,
        ),
        border: selected
            ? accent.withValues(alpha: 0.72)
            : LearnHubTileChrome.edge(
                tint,
                scheme,
                enabled: enabled,
                strength: 0.72,
              ),
        glow: selected ? tint : null,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            onLongPress: onLongPressed,
            child: Padding(
              padding: const EdgeInsets.all(TopicDeckChipsRow.tilePadding),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _TopicDeckRow extends StatelessWidget {
  const _TopicDeckRow({
    required this.leading,
    required this.label,
    required this.selected,
    required this.tint,
  });

  final Widget leading;
  final String label;
  final bool selected;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = LearnHubTileChrome.accent(tint);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        leading,
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              fontSize: AppTypography.scaleFontSize(13),
              height: 1.15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
            ),
          ),
        ),
        if (selected) ...[
          const SizedBox(width: 4),
          Icon(
            Icons.check_rounded,
            size: 16,
            color: accent,
          ),
        ],
      ],
    );
  }
}

class _TopicDeckGlyph extends StatelessWidget {
  const _TopicDeckGlyph({
    this.icon,
    this.emoji,
    required this.tint,
    required this.enabled,
  });

  final IconData? icon;
  final String? emoji;
  final Color tint;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = enabled
        ? LearnHubTileChrome.accent(tint)
        : scheme.onSurface.withValues(alpha: 0.38);
    final well = Color.alphaBlend(
      tint.withValues(alpha: enabled ? 0.50 : 0.12),
      scheme.surface,
    );
    const size = TopicDeckChipsRow.glyphSize;
    const emojiSize = TopicDeckChipsRow.iconSize;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: well,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(
          child: emoji != null
              ? Text(
                  emoji!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: emojiSize,
                    height: 1,
                  ),
                  strutStyle: const StrutStyle(
                    fontSize: emojiSize,
                    height: 1,
                    leading: 0,
                    forceStrutHeight: true,
                  ),
                )
              : Icon(icon, size: 15, color: accent),
        ),
      ),
    );
  }
}

Color _tintForTopic(Topic topic) {
  if (topic.visibility != 'public') {
    return LearnHubActionButton.reviewTint;
  }
  if (topic.isWordsDeck) {
    return LearnHubActionButton.learnTint;
  }
  return LearnHubActionButton.practiceTint;
}
