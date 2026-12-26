import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/language_menu_section_header.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Opens the menu of the [AuthLanguageDropdown] that has [key], as a tap on its field does.
/// Nothing while it is disabled or not on screen.
void openAuthLanguageDropdown(GlobalKey key) {
  final root = key.currentContext;
  if (root == null) return;
  VoidCallback? open;
  void visit(Element element) {
    if (open != null) return;
    final widget = element.widget;
    if (widget is InkWell && widget.onTap != null) {
      open = widget.onTap;
    } else if (widget is GestureDetector && widget.onTap != null) {
      open = widget.onTap;
    } else {
      element.visitChildren(visit);
    }
  }

  root.visitChildElements(visit);
  open?.call();
}

/// Language dropdown matching auth/sign-up styling.
class AuthLanguageDropdown extends StatelessWidget {
  final String label;
  final String hint;
  final Language? value;
  final ValueChanged<Language?> onChanged;
  final List<Language> languages;
  final bool isLoading;

  /// Per-language summary stats used to sort the learning-languages section.
  final Map<String, LanguageLearningSortMetrics>? sortMetrics;

  const AuthLanguageDropdown({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
    required this.languages,
    required this.isLoading,
    this.sortMetrics,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final softBorderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: softBorderSide,
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(color: scheme.primary, width: 2),
    );
    final orderedItems = buildLearningLanguageOrderedItems(
      languages: languages,
      sortMetrics: sortMetrics,
      displayName: (l) => getLanguageDisplayName(context, l),
    );
    final l10n = AppLocalizations.of(context)!;
    final menuChoices = <_AuthLangChoice>[];
    _AuthLangChoice? selectedChoice;
    for (final item in orderedItems) {
      if (item is! Language) continue;
      final choice = _AuthLangChoice(item, menuChoices.length);
      menuChoices.add(choice);
      if (selectedChoice == null && value?.code == item.code) {
        selectedChoice = choice;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
                height: 1.35,
              ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<_AuthLangChoice?>(
          key: ValueKey(selectedChoice),
          initialValue: selectedChoice,
          decoration: InputDecoration(
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          hint: Text(hint),
          isExpanded: true,
          isDense: true,
          items: [
            // Disabled like the section headers, which share its null value:
            // an enabled null item next to them trips Flutter's one-match
            // assert while nothing is picked.
            DropdownMenuItem<_AuthLangChoice?>(
              value: null,
              enabled: false,
              child: Text(
                hint,
                style: TextStyle(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
              ),
            ),
            ...() {
              var occurrence = 0;
              return orderedItems.map<DropdownMenuItem<_AuthLangChoice?>>(
                (item) {
                  if (item is LearningLanguageSectionHeader) {
                    return DropdownMenuItem<_AuthLangChoice?>(
                      value: null,
                      enabled: false,
                      child: LanguageMenuSectionHeaderTile(
                        header: item,
                        label: languageMenuSectionLabel(l10n, item),
                      ),
                    );
                  }
                  final lang = item as Language;
                  final choice = _AuthLangChoice(lang, occurrence++);
                  final isSelected = value?.code == lang.code;
                  return DropdownMenuItem<_AuthLangChoice?>(
                    value: choice,
                    child: Row(
                      children: [
                        LanguageFlagWidget(languageCode: lang.code, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            getLanguageDisplayName(context, lang),
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  fontWeight:
                                      isSelected ? FontWeight.w700 : null,
                                ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.check_rounded,
                          size: 16,
                          color:
                              isSelected ? scheme.primary : Colors.transparent,
                        ),
                      ],
                    ),
                  );
                },
              );
            }(),
          ],
          onChanged: isLoading ? null : (choice) => onChanged(choice?.language),
        ),
      ],
    );
  }
}

class _AuthLangChoice {
  const _AuthLangChoice(this.language, this.occurrence);

  final Language language;
  final int occurrence;

  @override
  bool operator ==(Object other) =>
      other is _AuthLangChoice &&
      other.occurrence == occurrence &&
      other.language.code == language.code;

  @override
  int get hashCode => Object.hash(language.code, occurrence);
}
