part of 'filter_sheet.dart';

extension _FilterSheetStateSearch on _FilterSheetState {
  Widget _buildSearchSection() {
    final controller = _searchController!;
    final onChanged = widget.onSearchQueryChanged!;
    return StatefulBuilder(
      builder: (context, setMenuState) {
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TextField(
                  controller: controller,
                  textCapitalization: TextCapitalization.sentences,
                  onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
                  onChanged: (value) {
                    onChanged(value);
                    setMenuState(() {});
                    _afterPendingChanged();
                  },
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.filterSearchHint,
                    prefixIcon: Icon(
                      Icons.search,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                    ),
                    suffixIcon: controller.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(
                              Icons.clear,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            ),
                            onPressed: () {
                              controller.clear();
                              onChanged('');
                              setMenuState(() {});
                              _afterPendingChanged();
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
