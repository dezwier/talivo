import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_widgets.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The order the Cards grid shows a deck's symbols in.
enum SymbolsSort {
  /// As taught: row after row.
  course,

  /// Shuffled, so a symbol's place gives nothing away.
  random,
}

/// The Symbols filter: the decks the lessons and the bins are about (Hiragana, Katakana), each a
/// chip to turn on or off, as the Words filter's chips. A tap applies at once ([onChanged]); the
/// last deck on stays on. With [sort] (the Cards grid) also the order of the symbols: as taught or
/// shuffled.
Future<void> showSymbolFilterSheet(
  BuildContext context, {
  required List<SymbolDeck> decks,
  required Set<String> selected,
  required ValueChanged<Set<String>> onChanged,
  SymbolsSort? sort,
  ValueChanged<SymbolsSort>? onSortChanged,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SymbolFilterSheet(
        decks: decks,
        selected: selected,
        onChanged: onChanged,
        sort: sort,
        onSortChanged: onSortChanged,
      ),
    );

class SymbolFilterSheet extends StatefulWidget {
  const SymbolFilterSheet({
    super.key,
    required this.decks,
    required this.selected,
    required this.onChanged,
    this.sort,
    this.onSortChanged,
  });

  final List<SymbolDeck> decks;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  /// The order picked; null: the sheet has no sort (the lessons').
  final SymbolsSort? sort;
  final ValueChanged<SymbolsSort>? onSortChanged;

  static String sortKey(SymbolsSort sort) => 'symbol-filter-sort-${sort.name}';

  static const sheetKey = 'symbol-filter-sheet';
  static String deckKey(String key) => 'symbol-filter-deck-$key';

  @override
  State<SymbolFilterSheet> createState() => _SymbolFilterSheetState();
}

class _SymbolFilterSheetState extends State<SymbolFilterSheet> {
  late final Set<String> _selected = Set<String>.of(widget.selected);
  late SymbolsSort? _sort = widget.sort;

  void _toggle(String key) {
    if (_selected.contains(key)) {
      if (_selected.length == 1) return;
      _selected.remove(key);
    } else {
      _selected.add(key);
    }
    setState(() {});
    widget.onChanged(Set<String>.of(_selected));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      key: const ValueKey<String>(SymbolFilterSheet.sheetKey),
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
              child: Text(l10n.filterFiltersTitle,
                  style: theme.textTheme.titleMedium),
            ),
            // A single deck has nothing to pick.
            if (widget.decks.length > 1)
              Padding(
                padding:
                    EdgeInsets.fromLTRB(20, 0, 20, _sort == null ? 24 : 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final deck in widget.decks)
                      FilterSheetChip(
                        key: ValueKey<String>(
                            SymbolFilterSheet.deckKey(deck.key)),
                        label: deck.name,
                        isSelected: _selected.contains(deck.key),
                        onTap: () => _toggle(deck.key),
                        minWidth: 72,
                      ),
                  ],
                ),
              ),
            if (_sort case final sort?) ...[
              if (widget.decks.length > 1)
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Divider(height: 1)),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FilterSheetVerticalTitle(
                        l10n.dictionaryVisibilitySortLabel),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final option in SymbolsSort.values)
                            FilterSheetChip(
                              key: ValueKey<String>(
                                  SymbolFilterSheet.sortKey(option)),
                              label: switch (option) {
                                SymbolsSort.course =>
                                  l10n.dictionarySortPackOrder,
                                SymbolsSort.random => l10n.dictionarySortRandom,
                              },
                              isSelected: option == sort,
                              onTap: () {
                                if (option == sort) return;
                                setState(() => _sort = option);
                                widget.onSortChanged?.call(option);
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
