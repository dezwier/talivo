import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/first_learner_notice.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_widget.dart';

/// Stateless placeholder builders used by dictionary card faces.
class DictionaryItemPlaceholderBuilders {
  static Widget buildMissingLanguageSection(BuildContext context) {
    return Text(
      'Language unavailable for this side',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
            fontStyle: FontStyle.italic,
          ),
    );
  }

  static Widget buildPlaceholderSection({
    required BuildContext context,
    required String languageCode,
    required bool showGenerateButton,
    required bool isGenerating,
    required VoidCallback? onGeneratePressed,
  }) {
    if (isGenerating && onGeneratePressed == null) {
      return _buildGeneratingSkeleton(
        context: context,
        languageCode: languageCode,
      );
    }
    if (!isGenerating) {
      FirstLearnerNotice.missingTranslation(context, languageCode);
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Align(
        alignment: Alignment.centerLeft,
        child: MissingLemmaRow(
          languageCode: languageCode,
          centeredLayout: true,
          showGenerateButton: showGenerateButton,
          isGenerating: isGenerating,
          onGeneratePressed: onGeneratePressed,
        ),
      ),
    );
  }

  static Widget _buildGeneratingSkeleton({
    required BuildContext context,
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
}
