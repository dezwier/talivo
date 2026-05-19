part of 'dictionary_item.dart';

/// Empty / generation-in-progress placeholders shown when a card lemma is
/// missing in a given language.
extension _DictionaryItemFacePlaceholders on _DictionaryItemWidgetState {
  Widget _buildHubLemmaGeneratingSkeleton(
    BuildContext context, {
    required String languageCode,
  }) {
    final theme = Theme.of(context);
    final lineColor = theme.colorScheme.onSurface.withValues(alpha: 0.14);
    final titleStyle = theme.textTheme.titleSmall;
    final phraseHeight = (titleStyle?.fontSize ?? 16) *
        (titleStyle?.height ?? 1.25);
    final descHeight = phraseHeight * 0.72;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LanguageFlagWidget(
            languageCode: languageCode,
            size: 18,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: phraseHeight,
                  width: 132,
                  decoration: BoxDecoration(
                    color: lineColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: descHeight,
                  width: 200,
                  decoration: BoxDecoration(
                    color: lineColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissingLanguageSection(BuildContext context) {
    return Text(
      'Language unavailable for this side',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            fontStyle: FontStyle.italic,
          ),
    );
  }

  Widget _buildPlaceholderSection(
    BuildContext context, {
    required String languageCode,
    required int conceptId,
  }) {
    final stateKey = _missingLemmaStateKey(
      conceptId: conceptId,
      languageCode: languageCode,
    );
    final isGenerating = widget.isLemmaGenerationInProgress ||
        _generatingMissingLemmaKeys.contains(stateKey);
    if (isGenerating && widget.onGenerateMissingLemma == null) {
      return _buildHubLemmaGeneratingSkeleton(
        context,
        languageCode: languageCode,
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Align(
        alignment: Alignment.centerLeft,
        child: MissingLemmaRow(
          languageCode: languageCode,
          centeredLayout: true,
          showGenerateButton: widget.onGenerateMissingLemma != null &&
              !widget.isLemmaGenerationInProgress,
          isGenerating: isGenerating,
          onGeneratePressed: widget.onGenerateMissingLemma == null
              ? null
              : () => _onGenerateMissingLemma(
                    conceptId: conceptId,
                    languageCode: languageCode,
                  ),
        ),
      ),
    );
  }

  Future<void> _onGenerateMissingLemma({
    required int conceptId,
    required String languageCode,
  }) async {
    final callback = widget.onGenerateMissingLemma;
    if (callback == null) return;
    final stateKey = _missingLemmaStateKey(
      conceptId: conceptId,
      languageCode: languageCode,
    );
    if (_generatingMissingLemmaKeys.contains(stateKey)) return;
    _setMissingLemmaGeneration(stateKey, isGenerating: true);
    try {
      await callback(conceptId, languageCode);
      if (!mounted) return;
      _markAwaitingAutoGrammarForConcept(conceptId);
    } finally {
      if (mounted) {
        _setMissingLemmaGeneration(stateKey, isGenerating: false);
      }
    }
  }
}
