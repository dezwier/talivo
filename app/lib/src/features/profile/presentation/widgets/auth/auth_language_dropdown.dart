import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Language dropdown matching auth/sign-up styling.
class AuthLanguageDropdown extends StatelessWidget {
  final String label;
  final String hint;
  final Language? value;
  final ValueChanged<Language?> onChanged;
  final List<Language> languages;
  final bool isLoading;

  /// Per-language practiced (`leitner_bin >= 1`) `user_lemma_script` counts for
  /// the current user. When provided, languages with a positive count are shown
  /// first (sorted by count desc), separated from the rest by a divider.
  final Map<String, int>? activityCounts;

  /// Language code that should always appear at the top of the learning-languages
  /// section, even if it has zero activity (typically `user.langLearning`).
  final String? pinnedLanguageCode;

  const AuthLanguageDropdown({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
    required this.languages,
    required this.isLoading,
    this.activityCounts,
    this.pinnedLanguageCode,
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
    final orderedItems = activityCounts != null
        ? buildLearningLanguageOrderedItems(
            languages: languages,
            activityCounts: activityCounts!,
            pinnedLanguageCode: pinnedLanguageCode,
            displayName: (l) => getLanguageDisplayName(context, l),
          )
        : (List<Language>.from(languages)
              ..sort((a, b) => getLanguageDisplayName(context, a)
                  .compareTo(getLanguageDisplayName(context, b))))
            .cast<LearningLanguageOrderedItem>();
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
        DropdownButtonFormField<Language?>(
          value: value,
          decoration: InputDecoration(
            border: outlineBorder,
            enabledBorder: outlineBorder,
            focusedBorder: focusedBorder,
            filled: true,
            fillColor: Theme.of(context).colorScheme.surface,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
          hint: Text(hint),
          isExpanded: true,
          isDense: true,
          items: [
            DropdownMenuItem<Language?>(
              value: null,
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
            ...orderedItems.map<DropdownMenuItem<Language?>>(
              (item) {
                if (item is LearningLanguageDividerItem) {
                  return DropdownMenuItem<Language?>(
                    value: null,
                    enabled: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Container(
                        height: 1,
                        decoration: BoxDecoration(
                          color: scheme.outline.withValues(alpha: isLight ? 0.28 : 0.4),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                  );
                }
                final lang = item as Language;
                final isSelected = value?.code == lang.code;
                return DropdownMenuItem<Language?>(
                  value: lang,
                  child: Row(
                    children: [
                      LanguageFlagWidget(languageCode: lang.code, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          getLanguageDisplayName(context, lang),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: isSelected ? FontWeight.w700 : null,
                              ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: isSelected ? scheme.primary : Colors.transparent,
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          onChanged: isLoading ? null : onChanged,
        ),
      ],
    );
  }
}
