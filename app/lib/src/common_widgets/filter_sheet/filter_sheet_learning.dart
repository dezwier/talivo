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

  Widget _buildLearningStatusFilter() {
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentStatus =
            _pendingLearningStatus ?? widget.filterState.selectedLearningStatus;
        final allSelected =
            currentStatus.length == kAllLearningStatuses.length &&
                currentStatus.containsAll(kAllLearningStatuses);
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FilterSheetVerticalTitle(
                  AppLocalizations.of(context)!.filterStatusSectionLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterSheetChip(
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
                    FilterSheetChip(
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
                    FilterSheetChip(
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
                    FilterSheetChip(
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
                    FilterSheetAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          if (allSelected) {
                            _pendingLearningStatus = <String>{};
                          } else {
                            _pendingLearningStatus =
                                Set<String>.from(kAllLearningStatuses);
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

  Widget _buildWordTypeFilter() {
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentTypes =
            _pendingWordTypes ?? widget.filterState.selectedWordTypes;
        final allSelected =
            currentTypes.length == kAllConceptWordTypes.length &&
                currentTypes.containsAll(kAllConceptWordTypes);
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FilterSheetVerticalTitle(
                  AppLocalizations.of(context)!.filterWordTypeSectionLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final key in kConceptWordTypeKeys)
                      FilterSheetChip(
                        key: ValueKey('filter_word_type_$key'),
                        label: conceptWordTypeLabel(key),
                        isSelected: currentTypes.contains(key),
                        onTap: () {
                          setMenuState(() {
                            final newSet = Set<String>.from(currentTypes);
                            if (currentTypes.contains(key)) {
                              newSet.remove(key);
                            } else {
                              newSet.add(key);
                            }
                            _pendingWordTypes = newSet;
                          });
                          _afterPendingChanged();
                        },
                      ),
                    FilterSheetAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          if (allSelected) {
                            _pendingWordTypes = <String>{};
                          } else {
                            _pendingWordTypes =
                                Set<String>.from(kAllConceptWordTypes);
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
