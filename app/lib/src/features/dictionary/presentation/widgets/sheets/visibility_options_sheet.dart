import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Embeddable content for visibility options (SORT, LANGUAGE).
/// Used as [FilterSheet] trailing content.
class VisibilityOptionsContent extends StatefulWidget {
  final List<Language> allLanguages;
  final Map<String, bool> languageVisibility;
  final DictionaryController? controller;
  final String? firstVisibleLanguage;
  final ValueChanged<String> onLanguageVisibilityToggled;
  /// When true, wraps sections in the local "Advanced" expansion tile.
  /// Set false when parent already provides an advanced wrapper.
  final bool showAdvancedHeader;

  const VisibilityOptionsContent({
    super.key,
    required this.allLanguages,
    required this.languageVisibility,
    required this.controller,
    this.firstVisibleLanguage,
    required this.onLanguageVisibilityToggled,
    this.showAdvancedHeader = true,
  });

  @override
  State<VisibilityOptionsContent> createState() =>
      VisibilityOptionsContentState();
}

class VisibilityOptionsContentState extends State<VisibilityOptionsContent> {
  late Map<String, bool> _localVisibility;
  SortOption? _pendingSortOption;
  bool _pendingSortReversed = false;
  bool _isAdvancedExpanded = false;

  @override
  void initState() {
    super.initState();
    _localVisibility = Map<String, bool>.from(widget.languageVisibility);
    _pendingSortOption = widget.controller?.sortOption;
    _pendingSortReversed = widget.controller?.sortReversed ?? false;
  }

  @override
  void didUpdateWidget(VisibilityOptionsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.languageVisibility != widget.languageVisibility) {
      _localVisibility = Map<String, bool>.from(widget.languageVisibility);
    }
  }

  /// Apply pending sort changes. Call when parent sheet is dismissed.
  void applyPendingChanges() {
    if (widget.controller == null) return;
    final c = widget.controller!;
    if (_pendingSortOption != null && _pendingSortOption != c.sortOption) {
      c.setSortOption(
        _pendingSortOption!,
        firstVisibleLanguage: widget.firstVisibleLanguage,
      );
    }
    if (_pendingSortReversed != c.sortReversed) {
      c.setSortReversed(_pendingSortReversed);
    }
  }

  void _toggleLanguage(String languageCode) {
    final current = _localVisibility[languageCode] ?? false;
    final next = !current;
    if (current && !next) {
      final visibleCount =
          _localVisibility.values.where((isVisible) => isVisible).length;
      if (visibleCount <= 1) return;
    }
    if (!current && next) {
      final visibleCount =
          _localVisibility.values.where((isVisible) => isVisible).length;
      if (visibleCount >= LanguageVisibilityManager.maxVisibleLanguages) {
        return;
      }
    }
    setState(() {
      if (!_localVisibility.containsKey(languageCode)) {
        _localVisibility[languageCode] = false;
      }
      _localVisibility[languageCode] = next;
    });
    widget.onLanguageVisibilityToggled(languageCode);
  }

  static const EdgeInsets _kChipPadding =
      EdgeInsets.symmetric(horizontal: 6, vertical: 6);

  Widget _buildVerticalTitle(String title) {
    return RotatedBox(
      quarterTurns: -1,
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
      ),
    );
  }

  Widget _buildSquareIconButton({
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: _kChipPadding,
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          size: 22,
          color: isSelected
              ? Theme.of(context).colorScheme.onPrimaryContainer
              : Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }

  Widget _buildSortSection() {
    if (widget.controller == null) return const SizedBox.shrink();
    return StatefulBuilder(
      builder: (context, setMenuState) {
        final currentSortOption =
            _pendingSortOption ?? widget.controller!.sortOption;
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(AppLocalizations.of(context)!
                  .dictionaryVisibilitySortLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildSquareIconButton(
                      icon: Icons.sort_by_alpha,
                      isSelected: currentSortOption == SortOption.alphabetical,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption = SortOption.alphabetical;
                        });
                      },
                    ),
                    _buildSquareIconButton(
                      icon: Icons.access_time,
                      isSelected: currentSortOption ==
                          SortOption.timeCreatedRecentFirst,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption =
                              SortOption.timeCreatedRecentFirst;
                        });
                      },
                    ),
                    _buildSquareIconButton(
                      icon: Icons.category,
                      isSelected: currentSortOption == SortOption.topicIsland,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption = SortOption.topicIsland;
                        });
                      },
                    ),
                    _buildSquareIconButton(
                      icon: Icons.swap_vert,
                      isSelected: _pendingSortReversed,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortReversed = !_pendingSortReversed;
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

  Widget _buildLanguageSection() {
    return Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildVerticalTitle(AppLocalizations.of(context)!
              .dictionaryVisibilityLanguageLabel),
          const SizedBox(width: 8),
          Expanded(
            child: widget.allLanguages.isEmpty
                ? Padding(
                    padding: const EdgeInsets.only(left: 8.0),
                    child: Text(
                      AppLocalizations.of(context)!.dictionaryNoLanguagesAvailable,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6),
                          ),
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: () {
                      final sorted = List<Language>.from(widget.allLanguages)
                        ..sort((a, b) => getLanguageDisplayName(context, a)
                            .compareTo(getLanguageDisplayName(context, b)));
                      return sorted
                          .map((language) => _LanguageFlagButton(
                                language: language,
                                isVisible:
                                    _localVisibility[language.code] ?? false,
                                onTap: () => _toggleLanguage(language.code),
                              ))
                          .toList();
                    }(),
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final advancedChildren = <Widget>[
      if (widget.controller != null) ...[
        _buildSortSection(),
        const Divider(height: 1),
      ],
      _buildLanguageSection(),
    ];

    if (!widget.showAdvancedHeader) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: advancedChildren,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Theme(
          data: Theme.of(context).copyWith(
            dividerColor: Colors.transparent,
          ),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 4),
            childrenPadding: EdgeInsets.zero,
            initiallyExpanded: _isAdvancedExpanded,
            trailing: const SizedBox.shrink(),
            onExpansionChanged: (expanded) {
              setState(() => _isAdvancedExpanded = expanded);
            },
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.createAdvancedLabel,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
                const SizedBox(width: 4),
                Icon(
                  _isAdvancedExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_right_rounded,
                  size: 18,
                ),
              ],
            ),
            children: advancedChildren,
          ),
        ),
      ],
    );
  }
}

class _LanguageFlagButton extends StatelessWidget {
  final Language language;
  final bool isVisible;
  final VoidCallback onTap;

  const _LanguageFlagButton({
    required this.language,
    required this.isVisible,
    required this.onTap,
  });

  static const EdgeInsets _padding =
      EdgeInsets.symmetric(horizontal: 6, vertical: 6);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: _padding,
        decoration: BoxDecoration(
          color: isVisible
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isVisible
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
          ),
        ),
        child: LanguageFlagWidget(
          languageCode: language.code,
          size: 18,
        ),
      ),
    );
  }
}
