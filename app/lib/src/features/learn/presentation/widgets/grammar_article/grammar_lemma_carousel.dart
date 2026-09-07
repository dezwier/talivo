import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';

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
      return SizedBox(
        height: 202,
        child: LearnPulsingPlaceholder(
          builder: (context, fill) {
            return ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: EdgeInsets.only(right: i == 2 ? 0 : 10),
                    child: learnPlaceholderBone(
                      fill,
                      width: 148,
                      height: 202,
                      radius: 12,
                    ),
                  ),
              ],
            );
          },
        ),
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
          final term = HtmlEntityDecoder.decode(lemma.translation);
          return Padding(
            padding: EdgeInsets.only(right: i == lemmas.length - 1 ? 0 : 10),
            child: _GrammarLemmaCard(
              conceptId: lemma.conceptId,
              term: term,
              imageUrl: lemma.imageUrl,
              captionStyle: captionStyle,
              onTap: null,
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
    required this.imageUrl,
    required this.captionStyle,
    required this.onTap,
  });

  final int conceptId;
  final String term;
  final String? imageUrl;
  final TextStyle? captionStyle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final item = PairedDictionaryItem(
      conceptId: conceptId,
      imageUrl: imageUrl,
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
