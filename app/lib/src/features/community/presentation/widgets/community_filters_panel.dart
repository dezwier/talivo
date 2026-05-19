part of 'language_learners_tab.dart';

/// Filter row (timeframe + language picker + ranking selector), period
/// navigation and shared section/search helpers used by both the
/// leaderboards and friends tabs.
extension _CommunityFiltersPanel on _CommunityDrawerTabState {
  Widget _buildSectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 16.0, 0.0, 12.0),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserSearchField({
    required TextEditingController controller,
    required FocusNode focusNode,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      style: Theme.of(context).textTheme.bodySmall,
      decoration: InputDecoration(
        hintText: 'Search',
        isDense: true,
        isCollapsed: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 32,
          minHeight: 32,
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 8,
        ),
      ),
      textCapitalization: TextCapitalization.none,
      autocorrect: false,
    );
  }

  Widget _buildSectionHeaderWithInlineSearch({
    required String title,
    required IconData icon,
    required TextEditingController controller,
    required FocusNode focusNode,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 16.0, 0.0, 12.0),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 170,
            child: _buildUserSearchField(
              controller: controller,
              focusNode: focusNode,
            ),
          ),
        ],
      ),
    );
  }

  /// Small ranking toggle button, same style as profile section buttons.
  Widget _buildRankingButton(int index, IconData icon, String tooltip) {
    final isSelected = _selectedRankingIndex == index;
    return Tooltip(
      message: tooltip,
      waitDuration: Duration.zero,
      excludeFromSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            _mutateState(() {
              _selectedRankingIndex = index;
            });
          },
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            decoration: BoxDecoration(
              color: isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Icon(
              icon,
              size: 15,
              color: isSelected
                  ? Theme.of(context).colorScheme.onPrimaryContainer
                  : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFiltersSection() {
    final l10n = AppLocalizations.of(context)!;
    final languagesProvider = Provider.of<LanguagesProvider>(context);
    final languages = languagesProvider.languages;
    final allLanguageCodes = languages.map((l) => l.code).toSet();
    final allSelected = _selectedLanguages.isEmpty ||
        (_selectedLanguages.length == allLanguageCodes.length &&
            allLanguageCodes.every((code) => _selectedLanguages.contains(code)));
    final singleLanguageSelected = _selectedLanguages.length == 1;
    final selectedLanguageCode = singleLanguageSelected ? _selectedLanguages.first : null;
    // Use empty string for "All languages" so PopupMenuButton invokes onSelected (null is often not called)
    const String kAllLanguagesValue = '';
    final dropdownValue = allSelected ? kAllLanguagesValue : selectedLanguageCode;

    final sortedLanguages = List<Language>.from(languages)
      ..sort((a, b) =>
          getLanguageDisplayName(context, a).compareTo(getLanguageDisplayName(context, b)));

    return Padding(
      padding: const EdgeInsets.fromLTRB(0.0, 0.0, 0.0, 0.0),
      child: Row(
        children: [
          TimeFrameSelector(
            selectedTimeFrame: _timeFrame,
            onTimeFrameChanged: _onTimeFrameChanged,
          ),
          const SizedBox(width: 8),
          // Language filter: collapsed = icon/flag only + dropdown arrow; expanded menu = full width (flag + name)
          SizedBox(
            width: 60,
            child: languagesProvider.isLoading
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : PopupMenuButton<String>(
                    tooltip: l10n.leaderboardFilterTooltip,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 220),
                    offset: const Offset(0, 40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          (dropdownValue == kAllLanguagesValue || dropdownValue == null)
                              ? Icon(
                                  Icons.public,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                )
                              : ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: FittedBox(
                                      fit: BoxFit.contain,
                                      child: LanguageFlagWidget(
                                        languageCode: dropdownValue,
                                        size: 40,
                                      ),
                                    ),
                                  ),
                                ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.arrow_drop_down,
                            size: 16,
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ],
                      ),
                    ),
                    itemBuilder: (BuildContext context) => [
                      PopupMenuItem<String>(
                        value: kAllLanguagesValue,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.public,
                              size: 20,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                l10n.leaderboardFilterAllLanguages,
                                style: Theme.of(context).textTheme.bodyMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ...sortedLanguages.map(
                        (lang) => PopupMenuItem<String>(
                          value: lang.code,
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
                      ),
                    ],
                    onSelected: (String code) {
                      if (code == kAllLanguagesValue) {
                        _onLanguageSelectionChanged([]);
                      } else {
                        _onLanguageSelectionChanged([code]);
                      }
                    },
                  ),
          ),
          const Spacer(),
          _buildRankingButton(0, Icons.edit_outlined, AppLocalizations.of(context)!.leaderboardLeaderboardCreated),
          const SizedBox(width: 2),
          _buildRankingButton(1, Icons.menu_book, AppLocalizations.of(context)!.leaderboardLeaderboardLearning),
          const SizedBox(width: 2),
          _buildRankingButton(2, Icons.school, AppLocalizations.of(context)!.leaderboardLeaderboardGraduated),
        ],
      ),
    );
  }

  Widget _buildPeriodNavRow() {
    if (_periodOffset < _minPeriodOffset) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _mutateState(() => _periodOffset = _minPeriodOffset);
      });
    }
    final l10n = AppLocalizations.of(context)!;
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
    );
    final mutedColor = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7);
    const iconSize = 14.0;
    final canGoEarlier = !languageLearnersCannotGoEarlier(
      _timeFrame,
      _periodOffset,
      DateTime.now().toUtc(),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 2.0, bottom: 2.0),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: canGoEarlier
                    ? () {
                        _mutateState(() {
                          _periodOffset -= 1;
                        });
                        _loadCardsMade();
                        _loadCardsLearned();
                        _loadGraduated();
                      }
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: canGoEarlier
                      ? mutedColor
                      : mutedColor.withValues(alpha: 0.35),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chevron_left,
                      size: iconSize,
                      color: canGoEarlier
                          ? mutedColor
                          : mutedColor.withValues(alpha: 0.35),
                    ),
                    const SizedBox(width: 2),
                    Text(
                      l10n.leaderboardPrevious,
                      style: canGoEarlier
                          ? mutedStyle
                          : mutedStyle?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.35),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                languageLearnersPeriodLabel(_timeFrame, _effectivePeriodOffset, context),
                style: mutedStyle,
              ),
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _periodOffset < 0
                    ? () {
                        _mutateState(() {
                          _periodOffset += 1;
                        });
                        _loadCardsMade();
                        _loadCardsLearned();
                        _loadGraduated();
                      }
                    : null,
                style: TextButton.styleFrom(
                  foregroundColor: _periodOffset < 0
                      ? mutedColor
                      : mutedColor.withValues(alpha: 0.35),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l10n.leaderboardNext,
                      style: _periodOffset < 0
                          ? mutedStyle
                          : mutedStyle?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.35),
                            ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Icons.chevron_right,
                      size: iconSize,
                      color: _periodOffset < 0
                          ? mutedColor
                          : mutedColor.withValues(alpha: 0.35),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
