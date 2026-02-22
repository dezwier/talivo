import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Filter sheet for community leaderboard
class CommunityFilterSheet extends StatefulWidget {
  final List<Language> languages;
  final List<String> selectedLanguages;
  final bool isLoadingLanguages;
  final ValueChanged<List<String>> onLanguagesChanged;

  final ScrollController? scrollController;

  const CommunityFilterSheet({
    super.key,
    required this.languages,
    required this.selectedLanguages,
    this.isLoadingLanguages = false,
    required this.onLanguagesChanged,
    this.scrollController,
  });

  @override
  State<CommunityFilterSheet> createState() => _CommunityFilterSheetState();
}

class _CommunityFilterSheetState extends State<CommunityFilterSheet> {
  late List<String> _pendingLanguages;

  @override
  void initState() {
    super.initState();
    // If empty, default to all languages selected
    if (widget.selectedLanguages.isEmpty) {
      final allLanguageCodes = widget.languages.map((l) => l.code).toSet();
      _pendingLanguages = List<String>.from(allLanguageCodes);
    } else {
      _pendingLanguages = List<String>.from(widget.selectedLanguages);
    }
  }

  @override
  void didUpdateWidget(CommunityFilterSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedLanguages != widget.selectedLanguages) {
      // If empty, default to all languages selected
      if (widget.selectedLanguages.isEmpty) {
        final allLanguageCodes = widget.languages.map((l) => l.code).toSet();
        _pendingLanguages = List<String>.from(allLanguageCodes);
      } else {
        _pendingLanguages = List<String>.from(widget.selectedLanguages);
      }
    }
  }

  void _applyPendingChanges() {
    widget.onLanguagesChanged(_pendingLanguages);
  }

  void _toggleLanguage(String languageCode) {
    setState(() {
      final allLanguageCodes = widget.languages.map((l) => l.code).toSet();
      final allSelected = allLanguageCodes.isNotEmpty &&
          _pendingLanguages.length == allLanguageCodes.length &&
          allLanguageCodes.every((code) => _pendingLanguages.contains(code));
      
      if (allSelected) {
        // If all are selected, selecting one should deselect all others and select only this one
        _pendingLanguages = [languageCode];
      } else if (_pendingLanguages.contains(languageCode)) {
        // If this one is selected and we click it, select all (go back to all)
        _pendingLanguages = List<String>.from(allLanguageCodes);
      } else {
        // If clicking a different language, switch to only that one
        _pendingLanguages = [languageCode];
      }
    });
  }


  Widget _buildVerticalTitle(String title) {
    return RotatedBox(
      quarterTurns: -1,
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    Key? key,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    String? icon,
    Widget? iconWidget,
  }) {
    final hasIcon = iconWidget != null || (icon != null && icon.isNotEmpty);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        key: key,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconWidget != null)
              iconWidget
            else if (icon != null && icon.isNotEmpty)
              Text(
                icon,
                style: TextStyle(fontSize: AppTypography.scaleFontSize(18)),
              ),
            if (hasIcon) const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: isSelected
                        ? Theme.of(context).colorScheme.onPrimaryContainer
                        : Theme.of(context).colorScheme.onSurface,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAllOnButton({
    required bool allSelected,
    required VoidCallback onPressed,
  }) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0),
            width: 1,
            style: BorderStyle.solid,
          ),
        ),
        child: Text(
          allSelected ? AppLocalizations.of(context)!.filterAllOff : AppLocalizations.of(context)!.filterAllOn,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
            fontSize: AppTypography.scaleFontSize(12),
          ),
        ),
      ),
    );
  }

  Widget _buildLanguagesFilter() {
    if (widget.isLoadingLanguages) {
      return Padding(
        padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildVerticalTitle(AppLocalizations.of(context)!.dictionaryVisibilityLanguageLabel),
            const SizedBox(width: 8),
            const Expanded(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          ],
        ),
      );
    }

    return StatefulBuilder(
      builder: (context, setMenuState) {
        final allLanguageCodes = widget.languages.map((l) => l.code).toSet();
        final allSelected = allLanguageCodes.isNotEmpty &&
            _pendingLanguages.length == allLanguageCodes.length &&
            allLanguageCodes.every((code) => _pendingLanguages.contains(code));

        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(AppLocalizations.of(context)!.dictionaryVisibilityLanguageLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ...() {
                      final sorted = List<Language>.from(widget.languages)
                        ..sort((a, b) => getLanguageDisplayName(context, a)
                            .compareTo(getLanguageDisplayName(context, b)));
                      return sorted.map((language) {
                        final isSelected = _pendingLanguages.contains(language.code);
                        return _buildFilterChip(
                          key: ValueKey('lang_${language.code}'),
                          label: language.code.toUpperCase(),
                          iconWidget: LanguageFlagWidget(
                            languageCode: language.code,
                            size: 18,
                          ),
                          isSelected: isSelected,
                          onTap: () {
                            setMenuState(() {
                              _toggleLanguage(language.code);
                            });
                          },
                        );
                      }).toList();
                    }(),
                    _buildAllOnButton(
                      allSelected: allSelected,
                      onPressed: () {
                        setMenuState(() {
                          if (allSelected) {
                            // If all selected, clicking "All Off" doesn't make sense - keep all selected
                            // Actually, we want to keep all selected as default
                            _pendingLanguages = List<String>.from(allLanguageCodes);
                          } else {
                            // Select all languages
                            _pendingLanguages = List<String>.from(allLanguageCodes);
                          }
                        });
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


  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvoked: (didPop) {
        if (didPop) {
          _applyPendingChanges();
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = widget.scrollController != null
              ? constraints.maxHeight
              : MediaQuery.of(context).size.height * 0.9;
          return Container(
            height: height,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Title
            Padding(
              padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
              child: Row(
                children: [
                  Text(
                    AppLocalizations.of(context)!.filterFiltersTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      _applyPendingChanges();
                      Navigator.of(context).pop();
                    },
                  ),
                ],
              ),
            ),
            // Content
            Flexible(
              child: SingleChildScrollView(
                controller: widget.scrollController,
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildLanguagesFilter(),
                    // Bottom padding
                    SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
        },
      ),
    );
  }
}

/// Helper function to show the community filter bottom sheet
void showCommunityFilterSheet({
  required BuildContext context,
  required List<Language> languages,
  required List<String> selectedLanguages,
  bool isLoadingLanguages = false,
  required ValueChanged<List<String>> onLanguagesChanged,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => CommunityFilterSheet(
        languages: languages,
        selectedLanguages: selectedLanguages,
        isLoadingLanguages: isLoadingLanguages,
        onLanguagesChanged: onLanguagesChanged,
        scrollController: scrollController,
      ),
    ),
  );
}
