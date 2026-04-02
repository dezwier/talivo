import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Language dropdown matching auth/sign-up styling.
class AuthLanguageDropdown extends StatelessWidget {
  final String label;
  final String hint;
  final Language? value;
  final ValueChanged<Language?> onChanged;
  final List<Language> languages;
  final bool isLoading;

  const AuthLanguageDropdown({
    super.key,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
    required this.languages,
    required this.isLoading,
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
    final sortedLanguages = [...languages]
      ..sort((a, b) => getLanguageDisplayName(context, a).compareTo(getLanguageDisplayName(context, b)));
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
            ...sortedLanguages.map(
              (lang) => DropdownMenuItem<Language?>(
                value: lang,
                child: Row(
                  children: [
                    LanguageFlagWidget(languageCode: lang.code, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(getLanguageDisplayName(context, lang)),
                    ),
                  ],
                ),
              ),
            ),
          ],
          onChanged: isLoading ? null : onChanged,
        ),
      ],
    );
  }
}
