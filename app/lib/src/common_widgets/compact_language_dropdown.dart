import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// Compact language dropdown matching the leaderboard drawer style.
/// Single selection only (no "All languages" option).
class CompactLanguageDropdown extends StatelessWidget {
  static const double _menuItemHeight = 40;
  static const double _dividerMenuHeight = 18;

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
  /// Controls how trigger content is aligned inside its row.
  final MainAxisAlignment triggerMainAxisAlignment;
  /// Controls whether trigger row takes full available width.
  final MainAxisSize triggerMainAxisSize;
  /// When true, keeps the chevron pinned to the far right in full-width mode.
  final bool endAlignTrailingChevron;
  /// Applies form-field-like trigger styling/alignment.
  final bool matchFormFieldTriggerStyle;

  /// Per-language practiced (`leitner_bin >= 1`) `user_lemma_script` counts
  /// for the current user. When provided, languages with a positive count are
  /// shown first (sorted by count desc), separated from the rest by a divider.
  final Map<String, int>? activityCounts;

  /// Language code that should always appear at the top of the learning-languages
  /// section, even if it has zero activity (typically `user.langLearning`).
  final String? pinnedLanguageCode;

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
    this.triggerMainAxisAlignment = MainAxisAlignment.center,
    this.triggerMainAxisSize = MainAxisSize.min,
    this.endAlignTrailingChevron = false,
    this.matchFormFieldTriggerStyle = false,
    this.activityCounts,
    this.pinnedLanguageCode,
  });

  @override
  Widget build(BuildContext context) {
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

    final sortedLanguages = orderedItems.whereType<Language>().toList();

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
      itemBuilder: (BuildContext context) => orderedItems.map<PopupMenuEntry<String>>(
        (item) {
          if (item is LearningLanguageDividerItem) {
            final dividerColor = Theme.of(context)
                .colorScheme
                .outline
                .withValues(alpha: 0.28);
            return PopupMenuItem<String>(
              enabled: false,
              height: _dividerMenuHeight,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Container(
                height: 1,
                decoration: BoxDecoration(
                  color: dividerColor,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            );
          }
          final lang = item as Language;
          final isSelected = selectedLanguageCode == lang.code;
          return PopupMenuItem<String>(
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
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: isSelected ? FontWeight.w700 : null,
                        ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: isSelected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.transparent,
                ),
              ],
            ),
          );
        },
      ).toList(),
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
          final leadingContent = Row(
            mainAxisSize: MainAxisSize.min,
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
                  : LanguageFlagWidget(
                      languageCode: selectedLanguageCode!,
                      size: matchFormFieldTriggerStyle ? 20 : triggerFlagSize,
                    ),
              if (effectiveShowLanguageName && selectedLang != null) ...[
                SizedBox(width: matchFormFieldTriggerStyle ? 8 : 6),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: effectiveTextBudget),
                  child: Text(
                    getLanguageDisplayName(context, selectedLang),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ],
          );
          final hasEndChevron = endAlignTrailingChevron && showTrailingChevron;
          return Padding(
            padding: triggerPadding,
            child: Row(
              mainAxisSize: triggerMainAxisSize,
              mainAxisAlignment: triggerMainAxisAlignment,
              children: [
                if (hasEndChevron && matchFormFieldTriggerStyle)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: leadingContent,
                    ),
                  )
                else
                  leadingContent,
                if (hasEndChevron && !matchFormFieldTriggerStyle) const Spacer(),
                if (!hasEndChevron && effectiveShowLanguageName) const SizedBox(width: 2),
                if (showTrailingChevron)
                  Icon(
                    Icons.arrow_drop_down,
                    size: 24,
                    color: matchFormFieldTriggerStyle
                        ? IconTheme.of(context).color
                        : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
