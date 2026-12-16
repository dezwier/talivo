import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/language_menu_section_header.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// The learning languages in a bottom sheet (the bottom bar's language item): the code picked,
/// or null when dismissed. Same sections and order as the top bar's menu.
Future<String?> showLearningLanguageSheet(
  BuildContext context, {
  required List<Language> languages,
  String? selectedCode,
  Map<String, LanguageLearningSortMetrics>? sortMetrics,
}) {
  final items = buildLearningLanguageOrderedItems(
    languages: languages,
    sortMetrics: sortMetrics,
    displayName: (l) => getLanguageDisplayName(context, l),
  );
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        LearningLanguageSheet(items: items, selectedCode: selectedCode),
  );
}

class LearningLanguageSheet extends StatelessWidget {
  const LearningLanguageSheet(
      {super.key, required this.items, this.selectedCode});

  /// [Language]s and [LearningLanguageSectionHeader]s, in order.
  final List<LearningLanguageOrderedItem> items;
  final String? selectedCode;

  static const sheetKey = 'learning-language-sheet';

  static String rowKey(String code) => 'learning-language-$code';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return ConstrainedBox(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
      child: DecoratedBox(
        key: const ValueKey<String>(sheetKey),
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
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Text(
                  l10n.authSelectLearningLanguage,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    for (final item in items)
                      if (item is LearningLanguageSectionHeader)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                          child: LanguageMenuSectionHeaderTile(
                            header: item,
                            label: languageMenuSectionLabel(l10n, item),
                          ),
                        )
                      else if (item is Language)
                        _LanguageRow(
                            language: item,
                            selected: item.code == selectedCode),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({required this.language, required this.selected});

  final Language language;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected
            ? scheme.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          key: ValueKey<String>(LearningLanguageSheet.rowKey(language.code)),
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.of(context).pop(language.code),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                LanguageFlagWidget(languageCode: language.code, size: 24),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    getLanguageDisplayName(context, language),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (selected)
                  Icon(Icons.check_rounded, size: 20, color: scheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
