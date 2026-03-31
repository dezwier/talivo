import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart' show SortOption;
import 'package:archipelago/src/utils/language_display_name.dart';

/// Embeddable content for visibility options (SORT, LANGUAGE, DISPLAY).
/// Can be used inside [VisibilityOptionsSheet] or as [FilterSheet] trailing content.
class VisibilityOptionsContent extends StatefulWidget {
  final List<Language> allLanguages;
  final Map<String, bool> languageVisibility;
  final bool showDescription;
  final bool showExtraInfo;
  final bool showConceptInfo;
  final DictionaryController? controller;
  final String? firstVisibleLanguage;
  final ValueChanged<String> onLanguageVisibilityToggled;
  final ValueChanged<bool> onShowDescriptionChanged;
  final ValueChanged<bool> onShowExtraInfoChanged;
  final ValueChanged<bool> onShowConceptInfoChanged;
  /// When true, wraps sections in the local "Advanced" expansion tile.
  /// Set false when parent already provides an advanced wrapper.
  final bool showAdvancedHeader;

  const VisibilityOptionsContent({
    super.key,
    required this.allLanguages,
    required this.languageVisibility,
    required this.showDescription,
    required this.showExtraInfo,
    required this.showConceptInfo,
    required this.controller,
    this.firstVisibleLanguage,
    required this.onLanguageVisibilityToggled,
    required this.onShowDescriptionChanged,
    required this.onShowExtraInfoChanged,
    required this.onShowConceptInfoChanged,
    this.showAdvancedHeader = true,
  });

  @override
  State<VisibilityOptionsContent> createState() => VisibilityOptionsContentState();
}

class VisibilityOptionsContentState extends State<VisibilityOptionsContent> {
  late Map<String, bool> _localVisibility;
  late bool _localShowDescription;
  late bool _localShowExtraInfo;
  late bool _localShowConceptInfo;
  SortOption? _pendingSortOption;
  bool _pendingSortReversed = false;
  bool _isAdvancedExpanded = false;

  @override
  void initState() {
    super.initState();
    _localVisibility = Map<String, bool>.from(widget.languageVisibility);
    _localShowDescription = widget.showDescription;
    _localShowExtraInfo = widget.showExtraInfo;
    _localShowConceptInfo = widget.showConceptInfo;
    _pendingSortOption = widget.controller?.sortOption;
    _pendingSortReversed = widget.controller?.sortReversed ?? false;
  }

  @override
  void didUpdateWidget(VisibilityOptionsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.languageVisibility != widget.languageVisibility) {
      _localVisibility = Map<String, bool>.from(widget.languageVisibility);
    }
    if (oldWidget.showDescription != widget.showDescription) _localShowDescription = widget.showDescription;
    if (oldWidget.showExtraInfo != widget.showExtraInfo) _localShowExtraInfo = widget.showExtraInfo;
    if (oldWidget.showConceptInfo != widget.showConceptInfo) _localShowConceptInfo = widget.showConceptInfo;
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
    setState(() {
      if (!_localVisibility.containsKey(languageCode)) {
        _localVisibility[languageCode] = false;
      }
      _localVisibility[languageCode] = next;
    });
    widget.onLanguageVisibilityToggled(languageCode);
  }

  void _toggleDescription(bool value) {
    setState(() => _localShowDescription = value);
    widget.onShowDescriptionChanged(value);
  }

  void _toggleExtraInfo(bool value) {
    setState(() => _localShowExtraInfo = value);
    widget.onShowExtraInfoChanged(value);
  }

  void _toggleConceptInfo(bool value) {
    setState(() => _localShowConceptInfo = value);
    widget.onShowConceptInfoChanged(value);
  }

  static const EdgeInsets _kChipPadding = EdgeInsets.symmetric(horizontal: 6, vertical: 6);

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
              _buildVerticalTitle(AppLocalizations.of(context)!.dictionaryVisibilitySortLabel),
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
                      isSelected:
                          currentSortOption == SortOption.timeCreatedRecentFirst,
                      onTap: () {
                        setMenuState(() {
                          _pendingSortOption =
                              SortOption.timeCreatedRecentFirst;
                        });
                      },
                    ),
                    _buildSquareIconButton(
                      icon: Icons.category,
                      isSelected:
                          currentSortOption == SortOption.topicIsland,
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
          _buildVerticalTitle(AppLocalizations.of(context)!.dictionaryVisibilityLanguageLabel),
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

  Widget _buildDisplaySection() {
    return StatefulBuilder(
      builder: (context, setMenuState) {
        return Padding(
          padding: const EdgeInsets.only(top: 12.0, bottom: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildVerticalTitle(AppLocalizations.of(context)!.dictionaryVisibilityDisplayLabel),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildDisplayChip(
                      label: AppLocalizations.of(context)!.dictionaryDisplayConceptInfo,
                      isSelected: _localShowConceptInfo,
                      onTap: () {
                        final next = !_localShowConceptInfo;
                        setMenuState(() => _localShowConceptInfo = next);
                        _toggleConceptInfo(next);
                      },
                    ),
                    _buildDisplayChip(
                      label: AppLocalizations.of(context)!.dictionaryDisplayExtraInfo,
                      isSelected: _localShowExtraInfo,
                      onTap: () {
                        final next = !_localShowExtraInfo;
                        setMenuState(() => _localShowExtraInfo = next);
                        _toggleExtraInfo(next);
                      },
                    ),
                    _buildDisplayChip(
                      label: AppLocalizations.of(context)!.dictionaryDisplayDescription,
                      isSelected: _localShowDescription,
                      onTap: () {
                        final next = !_localShowDescription;
                        setMenuState(() => _localShowDescription = next);
                        _toggleDescription(next);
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

  Widget _buildDisplayChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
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
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? Theme.of(context).colorScheme.onPrimaryContainer
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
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
      const Divider(height: 1),
      _buildDisplaySection(),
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

/// Bottom drawer that exposes visibility-related options (language toggles and
/// card detail switches). Mirrors the look/feel of the filter drawer.
class VisibilityOptionsSheet extends StatefulWidget {
  final List<Language> allLanguages;
  final Map<String, bool> languageVisibility;
  final bool showDescription;
  final bool showExtraInfo;
  final bool showConceptInfo; // Controls images, concept info, and action buttons
  final DictionaryController? controller;
  final String? firstVisibleLanguage;
  final ValueChanged<String> onLanguageVisibilityToggled;
  final ValueChanged<bool> onShowDescriptionChanged;
  final ValueChanged<bool> onShowExtraInfoChanged;
  final ValueChanged<bool> onShowConceptInfoChanged;

  final ScrollController? scrollController;

  const VisibilityOptionsSheet({
    super.key,
    required this.allLanguages,
    required this.languageVisibility,
    required this.showDescription,
    required this.showExtraInfo,
    required this.showConceptInfo,
    required this.controller,
    this.firstVisibleLanguage,
    required this.onLanguageVisibilityToggled,
    required this.onShowDescriptionChanged,
    required this.onShowExtraInfoChanged,
    required this.onShowConceptInfoChanged,
    this.scrollController,
  });

  @override
  State<VisibilityOptionsSheet> createState() => _VisibilityOptionsSheetState();
}

class _VisibilityOptionsSheetState extends State<VisibilityOptionsSheet> {
  final GlobalKey<VisibilityOptionsContentState> _contentKey =
      GlobalKey<VisibilityOptionsContentState>();

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvoked: (didPop) {
        if (didPop) {
          _contentKey.currentState?.applyPendingChanges();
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
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                  child: Row(
                    children: [
                      Text(
                        AppLocalizations.of(context)!.dictionaryVisibilityLabel,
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
                          _contentKey.currentState?.applyPendingChanges();
                          Navigator.of(context).pop();
                        },
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    controller: widget.scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: VisibilityOptionsContent(
                      key: _contentKey,
                      allLanguages: widget.allLanguages,
                      languageVisibility: widget.languageVisibility,
                      showDescription: widget.showDescription,
                      showExtraInfo: widget.showExtraInfo,
                      showConceptInfo: widget.showConceptInfo,
                      controller: widget.controller,
                      firstVisibleLanguage: widget.firstVisibleLanguage,
                      onLanguageVisibilityToggled: widget.onLanguageVisibilityToggled,
                      onShowDescriptionChanged: widget.onShowDescriptionChanged,
                      onShowExtraInfoChanged: widget.onShowExtraInfoChanged,
                      onShowConceptInfoChanged: widget.onShowConceptInfoChanged,
                    ),
                  ),
                ),
                SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
              ],
            ),
          );
        },
      ),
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

  static const EdgeInsets _padding = EdgeInsets.symmetric(horizontal: 6, vertical: 6);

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
            width: 1,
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

/// Helper to open the visibility options drawer.
void showVisibilityOptionsSheet({
  required BuildContext context,
  required List<Language> allLanguages,
  required Map<String, bool> languageVisibility,
  required bool showDescription,
  required bool showExtraInfo,
  required bool showConceptInfo,
  DictionaryController? controller,
  String? firstVisibleLanguage,
  required ValueChanged<String> onLanguageVisibilityToggled,
  required ValueChanged<bool> onShowDescriptionChanged,
  required ValueChanged<bool> onShowExtraInfoChanged,
  required ValueChanged<bool> onShowConceptInfoChanged,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (sheetContext) => DraggableSheetWrapper(
      childBuilder: (scrollController) => VisibilityOptionsSheet(
        allLanguages: allLanguages,
        languageVisibility: languageVisibility,
        showDescription: showDescription,
        showExtraInfo: showExtraInfo,
        showConceptInfo: showConceptInfo,
        controller: controller,
        firstVisibleLanguage: firstVisibleLanguage,
        onLanguageVisibilityToggled: onLanguageVisibilityToggled,
        onShowDescriptionChanged: onShowDescriptionChanged,
        onShowExtraInfoChanged: onShowExtraInfoChanged,
        onShowConceptInfoChanged: onShowConceptInfoChanged,
        scrollController: scrollController,
      ),
    ),
  );
}

