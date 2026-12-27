part of 'filter_sheet.dart';

extension _FilterSheetStateLearning on _FilterSheetState {
  Widget _buildCardKindFilter() {
    final currentKinds =
        _pendingCardKinds ?? widget.filterState.selectedCardKinds;
    final allSelected = currentKinds.length == kAllCardKinds.length &&
        currentKinds.containsAll(kAllCardKinds);
    return Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilterSheetVerticalTitle(
              AppLocalizations.of(context)!.filterTypeSectionLabel),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterSheetChip(
                  key: const ValueKey('filter_type_words'),
                  label: AppLocalizations.of(context)!.filterTypeWords,
                  isSelected: currentKinds.contains('words'),
                  onTap: () {
                    _mutateFilterState(() {
                      final newSet = Set<String>.from(currentKinds);
                      if (currentKinds.contains('words')) {
                        newSet.remove('words');
                      } else {
                        newSet.add('words');
                      }
                      _pendingCardKinds = newSet;
                    });
                    _afterPendingChanged();
                  },
                ),
                FilterSheetChip(
                  key: const ValueKey('filter_type_sentences'),
                  label: AppLocalizations.of(context)!.filterTypeSentences,
                  isSelected: currentKinds.contains('sentences'),
                  onTap: () {
                    _mutateFilterState(() {
                      final newSet = Set<String>.from(currentKinds);
                      if (currentKinds.contains('sentences')) {
                        newSet.remove('sentences');
                      } else {
                        newSet.add('sentences');
                      }
                      _pendingCardKinds = newSet;
                    });
                    _afterPendingChanged();
                  },
                ),
                FilterSheetAllOnButton(
                  allSelected: allSelected,
                  onPressed: () {
                    _mutateFilterState(() {
                      if (allSelected) {
                        _pendingCardKinds = <String>{};
                      } else {
                        _pendingCardKinds = Set<String>.from(kAllCardKinds);
                      }
                    });
                    _afterPendingChanged();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What the screen adds under the type (sort, visibility, scripts).
  Widget _buildTrailingSection() {
    final trailing = widget.trailingContent;
    if (trailing == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [const Divider(height: 1), trailing],
    );
  }
}
