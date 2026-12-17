import 'package:flutter/material.dart';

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

/// Shows the cards of one Leitner bin, for any kind of card: [titleOf] names one, [keyOf] keys
/// its row. A card the path does not open yet ([isLocked]) is listed with a lock and does not
/// open; any other closes the sheet and opens with [onOpen]. An empty bin opens nothing.
Future<void> showLeitnerBinSheet<T>(
  BuildContext context, {
  required LeitnerBinData bin,
  required LeitnerSettings settings,
  required List<T> items,
  required String Function(T item) titleOf,
  required Key Function(T item) keyOf,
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
      rows: [
        for (final item in items)
          LeitnerBinSheetRow(
            key: keyOf(item),
            title: titleOf(item),
            locked: isLocked?.call(item) ?? false,
            onOpen: () {
              Navigator.of(sheetContext).pop();
              onOpen(item);
            },
          ),
      ],
    ),
  );
}

class LeitnerBinSheet extends StatelessWidget {
  const LeitnerBinSheet({super.key, required this.bin, required this.settings, required this.rows});

  final int bin;
  final LeitnerSettings settings;
  final List<Widget> rows;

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
                    Text('${rows.length}', style: theme.textTheme.titleMedium),
                  ],
                ),
              ),
              Flexible(
                child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: rows),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One card of a bin: its title, and a lock when the path does not open it yet.
class LeitnerBinSheetRow extends StatelessWidget {
  const LeitnerBinSheetRow({super.key, required this.title, required this.locked, required this.onOpen});

  final String title;
  final bool locked;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListTile(
      title: Text(title, style: locked ? TextStyle(color: muted) : null),
      subtitle: locked ? Text(l10n.learnBinCardLocked) : null,
      trailing: Icon(locked ? Icons.lock_rounded : Icons.chevron_right_rounded, color: muted),
      onTap: locked ? null : onOpen,
    );
  }
}
