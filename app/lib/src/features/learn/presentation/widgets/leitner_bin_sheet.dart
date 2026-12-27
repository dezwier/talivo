import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_interval_format.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// A bin's name: the new cards for bin 0, else "Bin n".
String leitnerBinTitle(AppLocalizations l10n, int bin) =>
    bin == 0 ? l10n.learnBinWithNewCards : l10n.aboutBinLabel(bin.toString());

/// When a bin's cards come back for review; null for bin 0 (not learned yet).
String? leitnerBinReviewLabel(BuildContext context, int bin, LeitnerSettings settings) => bin == 0
    ? null
    : AppLocalizations.of(context)!
        .learnReviewInTime(formatLeitnerInterval(context, settings.reviewIntervalHoursForBin(bin)));

/// Shows the cards of one Leitner bin as a grid of the subject's own small cards, the ones of
/// its Cards tab ([tileOf]: a rule's, a symbol's), [columnsFor] across and [heightFor] high.
/// [keyOf] keys a card's cell. A card the path does not open yet ([isLocked]) is faint under a
/// lock and does not open; any other closes the sheet and opens with [onOpen]. An empty bin
/// opens nothing.
Future<void> showLeitnerBinSheet<T>(
  BuildContext context, {
  required LeitnerBinData bin,
  required LeitnerSettings settings,
  required List<T> items,
  required Widget Function(BuildContext context, T item, VoidCallback onTap) tileOf,
  required Key Function(T item) keyOf,
  int Function(double width) columnsFor = CardTileRow.columnsFor,
  required double Function(double cellWidth) heightFor,
  double spacing = CardTileRow.defaultSpacing,
  bool Function(T item)? isLocked,
  required ValueChanged<T> onOpen,
}) async {
  if (items.isEmpty) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => LeitnerBinSheet(
      bin: bin.bin,
      settings: settings,
      columnsFor: columnsFor,
      heightFor: heightFor,
      spacing: spacing,
      cells: [
        for (final item in items)
          LeitnerBinSheetCell(
            key: keyOf(item),
            locked: isLocked?.call(item) ?? false,
            builder: (context) => tileOf(context, item, () {
              Navigator.of(sheetContext).pop();
              onOpen(item);
            }),
          ),
      ],
    ),
  );
}

class LeitnerBinSheet extends StatelessWidget {
  const LeitnerBinSheet({
    super.key,
    required this.bin,
    required this.settings,
    required this.cells,
    required this.heightFor,
    this.columnsFor = CardTileRow.columnsFor,
    this.spacing = CardTileRow.defaultSpacing,
  });

  final int bin;
  final LeitnerSettings settings;

  /// The bin's cards, in order: the cells of the grid.
  final List<Widget> cells;

  /// Cells across a grid [width] wide.
  final int Function(double width) columnsFor;

  /// A cell's height, from its width.
  final double Function(double cellWidth) heightFor;
  final double spacing;

  static const sheetKey = ValueKey<String>('leitner-bin-sheet');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final review = leitnerBinReviewLabel(context, bin, settings);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: DecoratedBox(
        key: sheetKey,
        decoration: BoxDecoration(
          color: dark ? AppColors.darkBackground : AppColors.lightBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: LeitnerBinChrome.fillForBin(bin, graduationBin: settings.graduationBin),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(leitnerBinTitle(l10n, bin), style: theme.textTheme.titleMedium),
                          if (review != null)
                            Text(review,
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    Text('${cells.length}', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = columnsFor(constraints.maxWidth);
                      final height = heightFor(CardTileRow.cellWidth(constraints.maxWidth, columns, spacing: spacing));
                      return ListView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.only(top: 4, bottom: 16),
                        itemCount: (cells.length + columns - 1) ~/ columns,
                        itemBuilder: (context, row) => Padding(
                          padding: EdgeInsets.only(top: row == 0 ? 0 : spacing),
                          child: CardTileRow(
                            columns: columns,
                            height: height,
                            spacing: spacing,
                            children: cells.skip(row * columns).take(columns).toList(),
                          ),
                        ),
                      );
                    },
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

/// One card of a bin in the grid: the subject's small card, faint under a lock when the path
/// does not open it yet (it then takes no tap).
class LeitnerBinSheetCell extends StatelessWidget {
  const LeitnerBinSheetCell({super.key, required this.builder, this.locked = false});

  final WidgetBuilder builder;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final tile = builder(context);
    if (!locked) return tile;
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(child: Opacity(opacity: 0.45, child: tile)),
        Positioned(
          top: 6,
          right: 6,
          child: Tooltip(
            message: AppLocalizations.of(context)!.learnBinCardLocked,
            child: Icon(Icons.lock_rounded, size: 16, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
