part of 'scaffold_from_image_exercise_widget.dart';

extension _ScaffoldFromImageExerciseContent
    on _ScaffoldFromImageExerciseWidgetState {
  Widget _buildScaffoldFromImageBody(BuildContext context) {
    // Get the exercise concept
    final exerciseConcept = widget.exercise.concept;
    final imageUrl = exerciseImageUrl(exerciseConcept['image_url'] as String?);
    final learningLemma =
        exerciseConcept['learning_lemma'] as Map<String, dynamic>?;
    final nativeLemma =
        exerciseConcept['native_lemma'] as Map<String, dynamic>?;

    if (imageUrl == null || imageUrl.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.image_not_supported,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No image available for this concept',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
      );
    }

    if (learningLemma == null || _originalPhrase.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.info_outline,
              size: 64,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'No phrase available for this concept',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: widget.onComplete,
              child: const Text('Skip'),
            ),
          ],
        ),
      );
    }

    final learningLanguageCode =
        (learningLemma['language_code'] as String? ?? '').toLowerCase();
    final learningScriptMeta = scriptMetaFromLemmaJson(learningLemma);
    final nativeScriptMeta = scriptMetaFromLemmaJson(nativeLemma);
    final applyLearningScriptSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.learningLanguage,
      entryKind: entryKindFromLemmaJson(learningLemma),
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.learningLanguage,
      sessionNativeLanguageCode: widget.nativeLanguage,
    );
    final isGraphemeMode =
        _segmentationMode == ExerciseSegmentationMode.grapheme;

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Image at the top (centered)
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 78.0, vertical: 24.0),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(
                  maxWidth: 300,
                  maxHeight: 300,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12.0),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12.0),
                  child: AspectRatio(
                    aspectRatio: 1.0,
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 1024,
                      cacheHeight: 1024,
                      filterQuality: FilterQuality.medium,
                      errorBuilder: (context, error, stackTrace) {
                        return Container(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: Icon(
                            Icons.broken_image,
                            size: 64,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.3),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Native language phrase below image
          if (nativeLemma != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Center(
                child: Text.rich(
                  TextSpan(
                    children: textSpansForSingleScriptPhrase(
                      (nativeLemma['language_code'] as String? ?? '')
                                  .toLowerCase() ==
                              'ev'
                          ? transcribeToTengwar(
                              nativeLemma['translation'] as String? ?? '',
                            )
                          : nativeLemma['translation'] as String? ?? '',
                      Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.7),
                              ) ??
                          TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                      scriptName: nativeScriptMeta.scriptName,
                      scriptCode: nativeScriptMeta.scriptCode,
                      useTengwarFont:
                          (nativeLemma['language_code'] as String? ?? '')
                                  .toLowerCase() ==
                              'ev',
                      applyDbScriptSizing: false,
                    ),
                  ),
                  textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                  textAlign: TextAlign.center,
                ),
              ),
            ),

          const SizedBox(height: 24),

          // Phrase builder section (middle)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _segmentationMode == ExerciseSegmentationMode.word
                          ? 'Build the phrase:'
                          : 'Build the text:',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                    ),
                    if (_selectedWords.isNotEmpty && !_hasAnswered)
                      TextButton(
                        onPressed: _handleResetAll,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 0),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Reset',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.5),
                                    decorationColor: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.3),
                                  ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: _selectedUnitHeight(
                      context,
                      isGraphemeMode: isGraphemeMode,
                    ),
                  ),
                  child: _selectedWords.isEmpty
                      ? Container(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Theme.of(context)
                                  .colorScheme
                                  .outline
                                  .withValues(alpha: 0.2),
                              width: 1,
                            ),
                          ),
                          child: Center(
                            child: Text(
                              _segmentationMode == ExerciseSegmentationMode.word
                                  ? 'Tap words below to build the phrase'
                                  : 'Tap units below to build the text',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.5),
                                    fontStyle: FontStyle.italic,
                                  ),
                            ),
                          ),
                        )
                      : Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _selectedWords.asMap().entries.map((entry) {
                            return _buildPhraseWordButton(
                              context,
                              entry.value,
                              entry.key,
                              learningLanguageCode: learningLanguageCode,
                              scriptName: learningScriptMeta.scriptName,
                              scriptCode: learningScriptMeta.scriptCode,
                              learningFontSizeFromApi:
                                  learningScriptMeta.learningFontSize,
                              applyDbScriptSizing: applyLearningScriptSizing,
                              learningFontSizingContext:
                                  learningFontSizingContext,
                              isGraphemeMode: isGraphemeMode,
                            );
                          }).toList(),
                        ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 26),

          // Word buttons section (bottom)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _segmentationMode == ExerciseSegmentationMode.word
                      ? 'Available words:'
                      : 'Available units:',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _availableWords.asMap().entries.map((entry) {
                    return _buildWordButton(
                      context,
                      entry.value,
                      false,
                      availableIndex: entry.key,
                      learningLanguageCode: learningLanguageCode,
                      scriptName: learningScriptMeta.scriptName,
                      scriptCode: learningScriptMeta.scriptCode,
                      learningFontSizeFromApi:
                          learningScriptMeta.learningFontSize,
                      applyDbScriptSizing: applyLearningScriptSizing,
                      learningFontSizingContext: learningFontSizingContext,
                      isGraphemeMode: isGraphemeMode,
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
