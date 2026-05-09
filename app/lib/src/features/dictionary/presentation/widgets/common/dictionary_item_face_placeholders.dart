part of 'dictionary_item.dart';

/// Empty / generation-in-progress placeholders shown when a card lemma is
/// missing in a given language.
extension _DictionaryItemFacePlaceholders on _DictionaryItemWidgetState {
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
    final isGenerating = _generatingMissingLemmaKeys.contains(stateKey);
    return MissingLemmaRow(
      languageCode: languageCode,
      centeredLayout: true,
      showGenerateButton: widget.onGenerateMissingLemma != null,
      isGenerating: isGenerating,
      onGeneratePressed: widget.onGenerateMissingLemma == null
          ? null
          : () => _onGenerateMissingLemma(
                conceptId: conceptId,
                languageCode: languageCode,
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
      if (!mounted) return;
      _setMissingLemmaGeneration(stateKey, isGenerating: false);
    }
  }
}
