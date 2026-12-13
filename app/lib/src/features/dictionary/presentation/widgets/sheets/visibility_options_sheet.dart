import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart' show SortOption;

/// Embeddable sort options for the dictionary filter sheet trailing area.
class VisibilityOptionsContent extends StatefulWidget {
  final DictionaryController? controller;
  /// When true, wraps sections in the local "Advanced" expansion tile.
  /// Set false when parent already provides an advanced wrapper.
  final bool showAdvancedHeader;

  const VisibilityOptionsContent({
    super.key,
    required this.controller,
    this.showAdvancedHeader = true,
  });

  @override
  State<VisibilityOptionsContent> createState() =>
      VisibilityOptionsContentState();
}

class VisibilityOptionsContentState extends State<VisibilityOptionsContent> {
  SortOption? _pendingSortOption;
  bool _isAdvancedExpanded = false;

  @override
  void initState() {
    super.initState();
    _pendingSortOption = widget.controller?.sortOption;
  }

  /// Apply pending sort changes. Call when parent sheet is dismissed.
  void applyPendingChanges() {
    if (widget.controller == null) return;
    final c = widget.controller!;
    if (_pendingSortOption != null && _pendingSortOption != c.sortOption) {
      c.setSortOption(_pendingSortOption!);
    }
  }

  static const EdgeInsets _kChipPadding =
      EdgeInsets.symmetric(horizontal: 6, vertical: 6);

  Widget _buildVerticalTitle(String title) {
    return RotatedBox(
      quarterTurns: -1,
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
      ),
    );
  }

  Widget _buildSquareTextButton({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: _kChipPadding,
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? Theme.of(context).colorScheme.onPrimaryContainer
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildSortSection() {
    if (widget.controller == null) return const SizedBox.shrink();
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentSortOption =
            _pendingSortOption ?? widget.controller!.sortOption;
        final l10n = AppLocalizations.of(context)!;
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(AppLocalizations.of(context)!
                  .dictionaryVisibilitySortLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildSquareTextButton(
                      label: l10n.dictionarySortPackOrder,
                      isSelected: currentSortOption == SortOption.packOrder,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption = SortOption.packOrder;
                        });
                      },
                    ),
                    _buildSquareTextButton(
                      label: l10n.dictionarySortRandom,
                      isSelected: currentSortOption == SortOption.random,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption = SortOption.random;
                        });
                      },
                    ),
                    _buildSquareTextButton(
                      label: l10n.dictionarySortAlphabetical,
                      isSelected: currentSortOption == SortOption.alphabetical,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption = SortOption.alphabetical;
                        });
                      },
                    ),
                    _buildSquareTextButton(
                      label: l10n.dictionarySortRecent,
                      isSelected: currentSortOption ==
                          SortOption.timeCreatedRecentFirst,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption =
                              SortOption.timeCreatedRecentFirst;
                        });
                      },
                    ),
                    _buildSquareTextButton(
                      label: l10n.dictionarySortOldest,
                      isSelected:
                          currentSortOption == SortOption.timeCreatedOldFirst,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption = SortOption.timeCreatedOldFirst;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final advancedChildren = <Widget>[
      if (widget.controller != null) _buildSortSection(),
    ];

    if (!widget.showAdvancedHeader) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: advancedChildren,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Theme(
          data: Theme.of(context).copyWith(
            dividerColor: Colors.transparent,
          ),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 4),
            childrenPadding: EdgeInsets.zero,
            initiallyExpanded: _isAdvancedExpanded,
            trailing: const SizedBox.shrink(),
            onExpansionChanged: (expanded) {
              setState(() => _isAdvancedExpanded = expanded);
            },
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.createAdvancedLabel,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _isAdvancedExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_right_rounded,
                  size: 18,
                ),
              ],
            ),
            children: advancedChildren,
          ),
        ),
      ],
    );
  }
}
