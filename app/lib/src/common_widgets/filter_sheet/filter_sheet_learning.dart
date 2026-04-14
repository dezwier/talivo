part of 'filter_sheet.dart';

extension _FilterSheetStateLearning on _FilterSheetState {
  Widget _buildLearningStatusFilter() {
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentStatus =
            _pendingLearningStatus ?? widget.filterState.selectedLearningStatus;
        final allStatuses = {'new', 'due', 'practiced', 'graduated'};
        final allSelected = currentStatus.length == allStatuses.length &&
            currentStatus.containsAll(allStatuses);
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(
                  AppLocalizations.of(context)!.filterStatusSectionLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildFilterChip(
                      key: const ValueKey('filter_status_new'),
                      label: AppLocalizations.of(context)!.filterStatusNew,
                      isSelected: currentStatus.contains('new'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('new')) {
                            newSet.remove('new');
                          } else {
                            newSet.add('new');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_practiced'),
                      label: AppLocalizations.of(context)!.filterStatusLearning,
                      isSelected: currentStatus.contains('practiced'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('practiced')) {
                            newSet.remove('practiced');
                          } else {
                            newSet.add('practiced');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_graduated'),
                      label:
                          AppLocalizations.of(context)!.filterStatusGraduated,
                      isSelected: currentStatus.contains('graduated'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('graduated')) {
                            newSet.remove('graduated');
                          } else {
                            newSet.add('graduated');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildFilterChip(
                      key: const ValueKey('filter_status_due'),
                      label: AppLocalizations.of(context)!.filterStatusDue,
                      isSelected: currentStatus.contains('due'),
                      onTap: () {
                        setMenuState(() {
                          final newSet = Set<String>.from(currentStatus);
                          if (currentStatus.contains('due')) {
                            newSet.remove('due');
                          } else {
                            newSet.add('due');
                          }
                          _pendingLearningStatus = newSet;
                        });
                        _afterPendingChanged();
                      },
                    ),
                    _buildAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          if (allSelected) {
                            _pendingLearningStatus = <String>{};
                          } else {
                            _pendingLearningStatus =
                                Set<String>.from(allStatuses);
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
      },
    );
  }

  Widget _buildAdvancedSection() {
    final hasTrailing = widget.trailingContent != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 1),
        _buildLearningStatusFilter(),
        if (hasTrailing) ...[
          const Divider(height: 1),
          widget.trailingContent!,
        ],
      ],
    );
  }
}
