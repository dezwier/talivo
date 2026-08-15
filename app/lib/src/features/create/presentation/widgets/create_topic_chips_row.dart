import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Topic deck picker for the create flow: header, a leading "New Deck" tile,
/// one row by default, two rows when there are 4+ decks.
class CreateTopicChipsRow extends StatelessWidget {
  final List<Topic> topics;
  final Set<int> selectedTopicIds;
  final bool isLoading;
  final bool enabled;
  final ValueChanged<Topic> onTopicPressed;
  final ValueChanged<Topic>? onTopicLongPressed;
  final VoidCallback onAddTopicPressed;
  final VoidCallback onManagePressed;

  static const double _gap = 8;
  static const double _minTileExtent = 72;
  static const double _maxTileExtent = 88;
  static const double _tileHeightShrink = 10;
  static const double _targetVisibleColumns = 4.15;
  static const double _tileRadius = 12;
  static const double _iconSize = 26;
  static const int _twoRowMinTopicCount = 4;

  const CreateTopicChipsRow({
    super.key,
    required this.topics,
    required this.selectedTopicIds,
    required this.isLoading,
    required this.enabled,
    required this.onTopicPressed,
    this.onTopicLongPressed,
    required this.onAddTopicPressed,
    required this.onManagePressed,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 16.0),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final selectedGreen = AppSnackbar.successBackground;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.school_outlined,
              size: 20,
              color: theme.colorScheme.onSurface,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.navTopicIslands,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _ManageButton(
              label: l10n.commonManageButton,
              enabled: enabled,
              onPressed: onManagePressed,
              selectedGreen: selectedGreen,
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final tileExtent = _tileExtentFor(constraints.maxWidth);
            final tileHeight = tileExtent - _tileHeightShrink;
            final tiles = <Widget>[
              _NewDeckTile(
                label: l10n.createNewDeck,
                enabled: enabled,
                width: tileExtent,
                height: tileHeight,
                onPressed: onAddTopicPressed,
              ),
              for (final topic in topics)
                _TopicDeckTile(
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
            final rowCount = topics.length >= _twoRowMinTopicCount ? 2 : 1;
            final gridHeight = rowCount * tileHeight + (rowCount - 1) * _gap;
            if (rowCount == 1) {
              return SizedBox(
                height: tileHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: tiles.length,
                  separatorBuilder: (_, __) => const SizedBox(width: _gap),
                  itemBuilder: (_, index) => tiles[index],
                ),
              );
            }
            final columnCount = (tiles.length / rowCount).ceil();
            final gridWidth =
                columnCount * tileExtent + (columnCount - 1) * _gap;
            return SizedBox(
              height: gridHeight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: gridWidth,
                  height: gridHeight,
                  child: Wrap(
                    direction: Axis.vertical,
                    spacing: _gap,
                    runSpacing: _gap,
                    children: tiles,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  static double _tileExtentFor(double maxWidth) {
    if (!maxWidth.isFinite || maxWidth <= 0) {
      return _minTileExtent;
    }
    final raw = (maxWidth - _gap * (_targetVisibleColumns.floor())) /
        _targetVisibleColumns;
    return raw.clamp(_minTileExtent, _maxTileExtent);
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

class _NewDeckTile extends StatelessWidget {
  final String label;
  final bool enabled;
  final double width;
  final double height;
  final VoidCallback onPressed;

  const _NewDeckTile({
    required this.label,
    required this.enabled,
    required this.width,
    required this.height,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = theme.colorScheme.outline.withValues(alpha: 0.38);
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(CreateTopicChipsRow._tileRadius),
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(CreateTopicChipsRow._tileRadius),
          child: CustomPaint(
            painter: _DashedRoundedRectPainter(
              color: borderColor,
              radius: CreateTopicChipsRow._tileRadius,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add,
                    size: CreateTopicChipsRow._iconSize,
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

class _TopicDeckTile extends StatelessWidget {
  final Topic topic;
  final bool selected;
  final double width;
  final double height;
  final Color selectedGreen;
  final VoidCallback onPressed;
  final VoidCallback? onLongPressed;

  const _TopicDeckTile({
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
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(CreateTopicChipsRow._tileRadius),
        child: InkWell(
          onTap: onPressed,
          onLongPress: onLongPressed,
          borderRadius: BorderRadius.circular(CreateTopicChipsRow._tileRadius),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: width,
                height: height,
                padding: const EdgeInsets.fromLTRB(5, 5, 5, 4),
                decoration: BoxDecoration(
                  borderRadius:
                      BorderRadius.circular(CreateTopicChipsRow._tileRadius),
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
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      icon,
                      style: TextStyle(
                        fontSize: AppTypography.scaleFontSize(
                          CreateTopicChipsRow._iconSize,
                        ),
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
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.68),
                        ),
                      ),
                    ),
                  ],
                ),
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
                        color: theme.colorScheme.surface,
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
