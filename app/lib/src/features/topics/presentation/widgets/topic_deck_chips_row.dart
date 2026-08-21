import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_typography.dart';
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
  static const double minTileExtent = 72;
  static const double maxTileExtent = 88;
  static const double tileHeightShrink = 10;
  static const double targetVisibleColumns = 4.15;
  static const double tileRadius = 12;
  static const double iconSize = 26;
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
    final selectedGreen = AppSnackbar.successBackground;

    Widget headerRow() {
      return Row(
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
          for (final action in titleActions) ...[
            const SizedBox(width: 10),
            action,
          ],
          const Spacer(),
          _ManageButton(
            label: l10n.commonManageButton,
            enabled: enabled,
            onPressed: onManagePressed,
            selectedGreen: selectedGreen,
          ),
        ],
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
                  final tileExtent = tileExtentFor(constraints.maxWidth);
                  final tileHeight = tileExtent - tileHeightShrink;
                  final tiles = <Widget>[
                    if (leadingBuilder != null)
                      leadingBuilder!(tileExtent, tileHeight),
                    for (final topic in topics)
                      TopicDeckTile(
                        topic: topic,
                        selected: selectedTopicIds.contains(topic.id),
                        width: tileExtent,
                        height: tileHeight,
                        selectedGreen: selectedGreen,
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
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: tiles.length,
                        separatorBuilder: (_, __) => const SizedBox(width: gap),
                        itemBuilder: (_, index) => tiles[index],
                      ),
                    );
                  }
                  final columnCount = (tiles.length / rowCount).ceil();
                  final gridWidth =
                      columnCount * tileExtent + (columnCount - 1) * gap;
                  return SizedBox(
                    height: gridHeight,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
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
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: child,
    );
  }
}

class TopicDeckTile extends StatelessWidget {
  final Topic topic;
  final bool selected;
  final double width;
  final double height;
  final Color selectedGreen;
  final VoidCallback onPressed;
  final VoidCallback? onLongPressed;

  const TopicDeckTile({
    super.key,
    required this.topic,
    required this.selected,
    required this.width,
    required this.height,
    required this.selectedGreen,
    required this.onPressed,
    this.onLongPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon =
        topic.icon != null && topic.icon!.isNotEmpty ? topic.icon! : '📁';
    return TopicDeckBox(
      width: width,
      height: height,
      selected: selected,
      selectedGreen: selectedGreen,
      onPressed: onPressed,
      onLongPressed: onLongPressed,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            icon,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(TopicDeckChipsRow.iconSize),
              height: 1.0,
            ),
          ),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              topic.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: AppTypography.scaleFontSize(11),
                height: 1.1,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.68),
              ),
            ),
          ),
        ],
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
    final theme = Theme.of(context);
    final selectedGreen = AppSnackbar.successBackground;
    return TopicDeckBox(
      width: width,
      height: height,
      selected: selected,
      selectedGreen: selectedGreen,
      onPressed: enabled ? onPressed : null,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.layers_outlined,
            size: TopicDeckChipsRow.iconSize,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.82),
          ),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: AppTypography.scaleFontSize(11),
                height: 1.1,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.68),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashed "New Deck" tile used on the create screen.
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
    final theme = Theme.of(context);
    final fill = theme.colorScheme.surfaceContainerHighest;
    final borderColor = theme.colorScheme.outline.withValues(alpha: 0.38);
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(TopicDeckChipsRow.tileRadius),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(TopicDeckChipsRow.tileRadius),
          child: CustomPaint(
            painter: _DashedRoundedRectPainter(
              color: borderColor,
              radius: TopicDeckChipsRow.tileRadius,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add,
                    size: TopicDeckChipsRow.iconSize,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.82),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: AppTypography.scaleFontSize(11),
                      height: 1.1,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class TopicDeckBox extends StatelessWidget {
  final double width;
  final double height;
  final bool selected;
  final Color selectedGreen;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPressed;
  final Widget child;

  const TopicDeckBox({
    super.key,
    required this.width,
    required this.height,
    required this.selected,
    required this.selectedGreen,
    required this.child,
    this.onPressed,
    this.onLongPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fill = theme.colorScheme.surfaceContainerHighest;
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(TopicDeckChipsRow.tileRadius),
        child: InkWell(
          onTap: onPressed,
          onLongPress: onLongPressed,
          borderRadius: BorderRadius.circular(TopicDeckChipsRow.tileRadius),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: width,
                height: height,
                padding: const EdgeInsets.fromLTRB(5, 5, 5, 4),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius:
                      BorderRadius.circular(TopicDeckChipsRow.tileRadius),
                  border: Border.all(
                    color: selected
                        ? selectedGreen
                        : theme.colorScheme.outline.withValues(alpha: 0.22),
                    width: selected ? 1.8 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: child,
              ),
              if (selected)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: selectedGreen,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: fill,
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.check,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ManageButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final VoidCallback onPressed;
  final Color selectedGreen;

  const _ManageButton({
    required this.label,
    required this.enabled,
    required this.onPressed,
    required this.selectedGreen,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selectedGreen.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selectedGreen,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ),
    );
  }
}

class _DashedRoundedRectPainter extends CustomPainter {
  static const double _strokeWidth = 1.2;
  static const double _dashLength = 4.5;
  static const double _gapLength = 3.5;

  final Color color;
  final double radius;

  const _DashedRoundedRectPainter({
    required this.color,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;
    final inset = _strokeWidth / 2;
    final rrect = RRect.fromLTRBR(
      inset,
      inset,
      size.width - inset,
      size.height - inset,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    canvas.drawPath(_dashPath(path), paint);
  }

  Path _dashPath(Path source) {
    final dashed = Path();
    for (final metric in source.computeMetrics()) {
      var distance = 0.0;
      var draw = true;
      while (distance < metric.length) {
        final length = draw ? _dashLength : _gapLength;
        final next = distance + length;
        if (draw) {
          dashed.addPath(
            metric.extractPath(distance, next.clamp(0, metric.length)),
            Offset.zero,
          );
        }
        distance = next;
        draw = !draw;
      }
    }
    return dashed;
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedRectPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.radius != radius;
  }
}
