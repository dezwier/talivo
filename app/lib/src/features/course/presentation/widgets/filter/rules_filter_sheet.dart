import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_widgets.dart';
import 'package:archipelago/src/common_widgets/filter_sheet_header_count.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/rules_filter.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Opens the rule cards' filter sheet over [context]: [filter] changes as the learner types and
/// taps, so the screen under it follows at once. [steps] are the cards the filter picks from (the
/// learned cards on Cards, the whole board on Learn): the sheet offers their subjects and counts
/// how many pass.
Future<void> showRulesFilterSheet(
  BuildContext context, {
  required RulesFilter filter,
  required List<CourseStep> Function() steps,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => RulesFilterSheet(filter: filter, steps: steps),
    );

/// The rule cards' filters, as the word cards' sheet looks: a search on the title, the subjects
/// (Sounds, Spelling, ...) and the type (Drill or Once).
class RulesFilterSheet extends StatefulWidget {
  const RulesFilterSheet({super.key, required this.filter, required this.steps});

  final RulesFilter filter;
  final List<CourseStep> Function() steps;

  static const searchKey = ValueKey<String>('rules-filter-search');
  static ValueKey<String> subjectKey(TheoryCardTopic subject) => ValueKey<String>('rules-filter-subject-${subject.name}');
  static ValueKey<String> typeKey(RuleType type) => ValueKey<String>('rules-filter-type-${type.name}');

  @override
  State<RulesFilterSheet> createState() => _RulesFilterSheetState();
}

class _RulesFilterSheetState extends State<RulesFilterSheet> {
  late final TextEditingController _search = TextEditingController(text: widget.filter.query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Turns [item] on or off in the set of what is off.
  static Set<T> _toggled<T>(Set<T> off, T item) => off.contains(item) ? ({...off}..remove(item)) : {...off, item};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final filter = widget.filter;
    return ListenableBuilder(
      listenable: filter,
      builder: (context, _) {
        final steps = widget.steps();
        final subjects = RulesFilter.subjectsOf(steps);
        final subjectsOff = filter.subjectsOff.intersection(subjects.toSet());
        final hasTypes = steps.any((step) => RuleType.of(step) != null);
        return Padding(
          // Above the keyboard while the search is typed.
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: Container(
            constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Center(child: SheetHandle()),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 5),
                  child: Row(
                    children: [
                      Text(
                        l10n.filterCardFiltersTitle,
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(left: 10, right: 8),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FilterSheetHeaderCount(
                              filtered: steps.where(filter.matches).length,
                              total: steps.length,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, media.padding.bottom + 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: FilterSheetSearchField(
                            key: RulesFilterSheet.searchKey,
                            controller: _search,
                            onChanged: (value) => filter.query = value,
                          ),
                        ),
                        if (subjects.isNotEmpty) ...[
                          const Divider(height: 1),
                          _section(
                            title: l10n.rulesFilterSubjectLabel,
                            allOn: subjectsOff.isEmpty,
                            onAll: () => filter.subjectsOff = subjectsOff.isEmpty ? subjects.toSet() : const {},
                            chips: [
                              for (final subject in subjects)
                                FilterSheetChip(
                                  key: RulesFilterSheet.subjectKey(subject),
                                  label: subject.label(l10n),
                                  isSelected: !subjectsOff.contains(subject),
                                  onTap: () => filter.subjectsOff = _toggled(subjectsOff, subject),
                                ),
                            ],
                          ),
                        ],
                        if (hasTypes) ...[
                          const Divider(height: 1),
                          _section(
                            title: l10n.filterTypeSectionLabel,
                            allOn: filter.typesOff.isEmpty,
                            onAll: () => filter.typesOff = filter.typesOff.isEmpty ? RuleType.values.toSet() : const {},
                            chips: [
                              for (final type in RuleType.values)
                                FilterSheetChip(
                                  key: RulesFilterSheet.typeKey(type),
                                  label: switch (type) {
                                    RuleType.drill => l10n.rulesFilterTypeDrill,
                                    RuleType.once => l10n.rulesFilterTypeOnce,
                                  },
                                  isSelected: !filter.typesOff.contains(type),
                                  onTap: () => filter.typesOff = _toggled(filter.typesOff, type),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A row of chips under its upright title, with All On / All Off, as on the word cards' sheet.
  Widget _section({
    required String title,
    required bool allOn,
    required VoidCallback onAll,
    required List<Widget> chips,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FilterSheetVerticalTitle(title),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [...chips, FilterSheetAllOnButton(allSelected: allOn, onPressed: onAll)],
              ),
            ),
          ],
        ),
      );
}
