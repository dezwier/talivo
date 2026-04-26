import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Compact language dropdown matching the leaderboard drawer style.
/// Single selection only (no "All languages" option).
class CompactLanguageDropdown extends StatelessWidget {
  static const double _menuItemHeight = 40;

  final String? selectedLanguageCode;
  final List<Language> languages;
  final ValueChanged<String?> onSelected;
  final bool isLoading;
  final String? tooltip;
  final bool showLanguageName;
  final double languageNameMaxWidth;
  /// When false, hides the trailing drop-down chevron (e.g. app bar flag-only).
  final bool showTrailingChevron;
  /// Visual size of the selected flag in the trigger.
  final double triggerFlagSize;
  /// Extra padding around the trigger content to increase tap area.
  final EdgeInsetsGeometry triggerPadding;

  const CompactLanguageDropdown({
    super.key,
    required this.selectedLanguageCode,
    required this.languages,
    required this.onSelected,
    this.isLoading = false,
    this.tooltip,
    this.showLanguageName = true,
    this.languageNameMaxWidth = 140,
    this.showTrailingChevron = true,
    this.triggerFlagSize = 20,
    this.triggerPadding = const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
  });

  @override
  Widget build(BuildContext context) {
    final sortedLanguages = List<Language>.from(languages)
      ..sort((a, b) =>
          getLanguageDisplayName(context, a).compareTo(getLanguageDisplayName(context, b)));

    if (isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    Language? selectedLang;
    if (selectedLanguageCode != null && selectedLanguageCode!.isNotEmpty) {
      for (final l in sortedLanguages) {
        if (l.code == selectedLanguageCode) {
          selectedLang = l;
          break;
        }
      }
    }

    return PopupMenuButton<String>(
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 220),
      offset: const Offset(0, 40),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
      ),
      onSelected: onSelected,
      itemBuilder: (BuildContext context) => sortedLanguages
          .map(
            (lang) => PopupMenuItem<String>(
              value: lang.code,
              height: _menuItemHeight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LanguageFlagWidget(
                    languageCode: lang.code,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      getLanguageDisplayName(context, lang),
                      style: Theme.of(context).textTheme.bodyMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          // Keep language name visible whenever there is a practical text budget.
          // Collapse only in genuinely tight layouts.
          final fixedControlsWidth = showTrailingChevron
              ? 52.0 // flag/icon + gap + arrow + padding
              : 32.0; // flag/icon + padding
          final computedTextBudget =
              maxWidth.isFinite ? (maxWidth - fixedControlsWidth) : languageNameMaxWidth;
          final effectiveTextBudget = computedTextBudget.clamp(0.0, languageNameMaxWidth);
          final effectiveShowLanguageName =
              showLanguageName && (!maxWidth.isFinite || effectiveTextBudget >= 38);
          return Padding(
            padding: triggerPadding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                selectedLanguageCode == null || selectedLanguageCode!.isEmpty
                    ? Icon(
                        Icons.language,
                        size: 18,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: SizedBox(
                          width: triggerFlagSize,
                          height: triggerFlagSize,
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: LanguageFlagWidget(
                              languageCode: selectedLanguageCode!,
                              size: 40,
                            ),
                          ),
                        ),
                      ),
                if (effectiveShowLanguageName && selectedLang != null) ...[
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: effectiveTextBudget),
                    child: Text(
                      getLanguageDisplayName(context, selectedLang),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.9),
                          ),
                    ),
                  ),
                ],
                if (effectiveShowLanguageName) const SizedBox(width: 2),
                if (showTrailingChevron)
                  Icon(
                    Icons.arrow_drop_down,
                    size: 16,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.7),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
