import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:archipelago/src/common_widgets/concept_drawer/concept_drawer.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';

Future<void> showGrammarArticleDrawer({
  required BuildContext context,
  required int grammarCatalogId,
  required String nativeLanguageCode,
  String? learningLanguageCode,
  GrammarCatalogFeature? feature,
}) async {
  final article = await GrammarCatalogService.getArticle(
    grammarCatalogId: grammarCatalogId,
    nativeLanguageCode: nativeLanguageCode,
  );

  GrammarCatalogFeature? resolvedFeature = feature;
  final normalizedLearning = learningLanguageCode?.trim().toLowerCase();
  final normalizedNative = nativeLanguageCode.trim().toLowerCase();
  if (resolvedFeature == null &&
      normalizedLearning != null &&
      normalizedLearning.isNotEmpty) {
    try {
      final features = await GrammarCatalogService.getFeatures(
        learningLanguageCode: normalizedLearning,
        nativeLanguageCode: normalizedNative,
      );
      for (final f in features) {
        if (f.id == grammarCatalogId) {
          resolvedFeature = f;
          break;
        }
      }
    } catch (_) {
      // Keep drawer usable even if metadata lookup fails.
    }
  }

  GrammarTaggedLemmasResponse? taggedResponse;
  try {
    taggedResponse = await GrammarCatalogService.getTaggedLemmas(
      grammarCatalogId: grammarCatalogId,
    );
  } catch (_) {
    taggedResponse = null;
  }

  if (!context.mounted) return;
  showGrammarArticleBottomSheet(
    context: context,
    article: article,
    feature: resolvedFeature,
    taggedLemmas: taggedResponse?.lemmas ?? const [],
    isLoadingTaggedLemmas: false,
    learningLanguageCode: learningLanguageCode,
    nativeLanguageCode: nativeLanguageCode,
  );
}

void showGrammarArticleBottomSheet({
  required BuildContext context,
  required GrammarArticle article,
  GrammarCatalogFeature? feature,
  List<GrammarTaggedLemma> taggedLemmas = const [],
  bool isLoadingTaggedLemmas = false,
  String? learningLanguageCode,
  String? nativeLanguageCode,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (ctx) {
      return DraggableSheetWrapper(
        childBuilder: (scrollController) => GrammarArticleDrawerView(
          article: article,
          feature: feature,
          taggedLemmas: taggedLemmas,
          isLoadingTaggedLemmas: isLoadingTaggedLemmas,
          learningLanguageCode: learningLanguageCode,
          nativeLanguageCode: nativeLanguageCode,
          scrollController: scrollController,
        ),
      );
    },
  );
}

class GrammarArticleDrawerView extends StatelessWidget {
  const GrammarArticleDrawerView({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.isLoadingTaggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    this.scrollController,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    String? categoryLabel;
    if (feature != null) {
      final parts = feature!.name.split('.');
      categoryLabel = parts.isNotEmpty
          ? _toTitleCase(parts.first.replaceAll('_', ' '))
          : null;
    }

    final cefrBg = feature != null
        ? _cefrPastelBgLocal(theme.colorScheme, feature!.cefr)
        : theme.colorScheme.surfaceContainerHighest;
    final cefrOnBg = _onPastelBg(cefrBg, theme.colorScheme);
    final categoryBg = categoryLabel != null
        ? _categoryPastelBgLocal(theme.colorScheme, categoryLabel)
        : theme.colorScheme.surfaceContainerHighest;
    final categoryOnBg = _onPastelBg(categoryBg, theme.colorScheme);

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;

        return Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 8),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    if (categoryLabel != null) ...[
                      Chip(
                        backgroundColor: categoryBg,
                        avatar: Icon(_categoryIconLocal(categoryLabel)),
                        label: Text(
                          categoryLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: categoryOnBg,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        side: BorderSide.none,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (feature != null)
                      Chip(
                        backgroundColor: cefrBg,
                        label: Text(
                          feature!.cefr,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: cefrOnBg,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        side: BorderSide.none,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                GrammarLemmaCarousel(
                  lemmas: taggedLemmas,
                  isLoading: isLoadingTaggedLemmas,
                  learningLanguageCode: learningLanguageCode,
                  nativeLanguageCode: nativeLanguageCode,
                ),
                const SizedBox(height: 22),
                Text(
                  article.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  article.description,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                MarkdownBody(
                  data: article.text,
                  selectable: true,
                  styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
                    p: theme.textTheme.bodyMedium?.copyWith(
                      height: 1.7,
                    ),
                  ),
                ),
                const SizedBox(height: 48),
              ],
            ),
          ),
        );
      },
    );
  }

  IconData _categoryIconLocal(String categoryLabel) {
    if (categoryLabel.trim().isEmpty) return Icons.book_rounded;
    final normalized = categoryLabel.trim().toLowerCase().replaceAll('_', ' ');

    switch (normalized) {
      case 'phonology':
        return Icons.hearing_rounded;
      case 'lexicon semantics':
      case 'lexonsementix':
        return Icons.library_books_rounded;
      case 'pragmatics':
        return Icons.chat_bubble_rounded;
      default:
        break;
    }

    const icons = <IconData>[
      Icons.translate_rounded,
      Icons.rule_rounded,
      Icons.format_list_bulleted_rounded,
      Icons.g_translate_rounded,
      Icons.spellcheck_rounded,
      Icons.subtitles_rounded,
      Icons.filter_alt_rounded,
      Icons.format_quote_rounded,
      Icons.auto_awesome_rounded,
      Icons.change_history_rounded,
      Icons.tonality_rounded,
      Icons.grid_view_rounded,
    ];

    var hash = 0;
    for (final codeUnit in normalized.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    final idx = hash % icons.length;
    return icons[idx];
  }

  Color _cefrPastelBgLocal(ColorScheme colorScheme, String cefr) {
    final normalized = cefr.trim().toUpperCase();
    final isDarkTheme = colorScheme.brightness == Brightness.dark;
    switch (normalized) {
      case 'A1':
        return isDarkTheme ? const Color(0xFF81C784) : const Color(0xFFC8E6C9);
      case 'A2':
        return isDarkTheme ? const Color(0xFF66BB6A) : const Color(0xFFA5D6A7);
      case 'B1':
        return isDarkTheme ? const Color(0xFF64B5F6) : const Color(0xFFBBDEFB);
      case 'B2':
        return isDarkTheme ? const Color(0xFF42A5F5) : const Color(0xFF90CAF9);
      case 'C1':
        return isDarkTheme ? const Color(0xFFFFD54F) : const Color(0xFFFFECB3);
      case 'C2':
        return isDarkTheme ? const Color(0xFFFFCA28) : const Color(0xFFFFE082);
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  Color _categoryPastelBgLocal(ColorScheme colorScheme, String categoryLabel) {
    final normalized = categoryLabel.trim().toLowerCase().replaceAll('_', ' ');
    if (normalized.isEmpty) return colorScheme.surfaceContainerHighest;
    final isDarkTheme = colorScheme.brightness == Brightness.dark;
    switch (normalized) {
      case 'phonology':
      case 'orthography':
      case 'ortography':
        return isDarkTheme ? const Color(0xFF66BB6A) : const Color(0xFFB7DCB8);
      case 'morphology':
      case 'morfology':
      case 'syntax':
      case 'lexicon semantics':
      case 'lexonsementix':
      case 'semantix':
        return isDarkTheme ? const Color(0xFF42A5F5) : const Color(0xFFA8CFF3);
      case 'pragmatics':
      case 'discourse':
      case 'discours':
        return isDarkTheme ? const Color(0xFFFFCA28) : const Color(0xFFFFE7A0);
      default:
        return colorScheme.surfaceContainerHighest;
    }
  }

  Color _onPastelBg(Color bg, ColorScheme colorScheme) {
    return bg.computeLuminance() < 0.4 ? Colors.white : colorScheme.onSurface;
  }

  String _toTitleCase(String input) {
    final normalized = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return normalized;
    return normalized
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          if (word.length <= 2) return word.toUpperCase();
          final lower = word.toLowerCase();
          return '${lower[0].toUpperCase()}${lower.substring(1)}';
        })
        .join(' ');
  }
}

class GrammarLemmaCarousel extends StatelessWidget {
  const GrammarLemmaCarousel({
    super.key,
    required this.lemmas,
    required this.isLoading,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
  });

  final List<GrammarTaggedLemma> lemmas;
  final bool isLoading;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const SizedBox(
        height: 202,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (lemmas.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final captionStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
      height: 1.2,
      fontWeight: FontWeight.w600,
    );

    return SizedBox(
      height: 202,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: lemmas.length,
        itemBuilder: (ctx, i) {
          final lemma = lemmas[i];
          final term = HtmlEntityDecoder.decode(lemma.term);
          return Padding(
            padding: EdgeInsets.only(right: i == lemmas.length - 1 ? 0 : 10),
            child: _GrammarLemmaCard(
              conceptId: lemma.conceptId,
              term: term,
              captionStyle: captionStyle,
              onTap: () {
                final learning = learningLanguageCode?.trim();
                final native = nativeLanguageCode?.trim();
                showConceptDrawer(
                  context,
                  conceptId: lemma.conceptId,
                  languageVisibility: {
                    if (native != null && native.isNotEmpty) native: true,
                    if (learning != null && learning.isNotEmpty) learning: true,
                  },
                  languagesToShow: [
                    if (native != null && native.isNotEmpty) native,
                    if (learning != null && learning.isNotEmpty) learning,
                  ],
                  targetLanguageCode: learning,
                  sourceLanguageCode: native,
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _GrammarLemmaCard extends StatelessWidget {
  const _GrammarLemmaCard({
    required this.conceptId,
    required this.term,
    required this.captionStyle,
    required this.onTap,
  });

  final int conceptId;
  final String term;
  final TextStyle? captionStyle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final item = PairedDictionaryItem(
      conceptId: conceptId,
      imageUrl: '/assets/$conceptId.jpg',
      cards: const [],
      topics: const [],
    );

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 144,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: theme.colorScheme.outline.withValues(alpha: 0.2),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.0,
                child: ConceptImageWidget(
                  item: item,
                  showEditButtons: false,
                  onEditButtonsChanged: () {},
                ),
              ),
              const SizedBox(height: 10),
              Text(
                term,
                style: captionStyle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
