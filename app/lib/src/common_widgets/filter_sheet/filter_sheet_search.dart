part of 'filter_sheet.dart';

extension _FilterSheetStateSearch on _FilterSheetState {
  Widget _buildSearchSection() {
    final onChanged = widget.onSearchQueryChanged!;
    return Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
      child: FilterSheetSearchField(
        controller: _searchController!,
        onChanged: (value) {
          onChanged(value);
          _afterPendingChanged();
        },
      ),
    );
  }
}
