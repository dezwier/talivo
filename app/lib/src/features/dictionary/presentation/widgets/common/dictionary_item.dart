import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/utils/language_emoji.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/slidable_lemma_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_info_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_image_buttons.dart';
import 'package:archipelago/src/constants/app_typography.dart';

class DictionaryItemWidget extends StatefulWidget {
  final PairedDictionaryItem item;
  final String? sourceLanguageCode;
  final String? targetLanguageCode;
  final Map<String, bool> languageVisibility;
  final List<String> languagesToShow;
  final bool showDescription;
  final bool showExtraInfo;
  final bool showImage;
  final bool showConceptInfo;
  final bool showActionButtons;
  final List<PairedDictionaryItem> allItems;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final Function(String)? onRegenerate;
  final Function(PairedDictionaryItem)? onItemUpdated;
  final Map<String, bool>? isRetrieving; // Map of languageCode -> isRetrieving

  const DictionaryItemWidget({
    super.key,
    required this.item,
    this.sourceLanguageCode,
    this.targetLanguageCode,
    required this.languageVisibility,
    required this.languagesToShow,
    this.showDescription = true,
    this.showExtraInfo = true,
    this.showImage = true,
    this.showConceptInfo = true,
    this.showActionButtons = true,
    required this.allItems,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onRegenerate,
    this.onItemUpdated,
    this.isRetrieving,
  });

  @override
  State<DictionaryItemWidget> createState() => _DictionaryItemWidgetState();
}

class _DictionaryItemWidgetState extends State<DictionaryItemWidget> {

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16.0),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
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
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: widget.showImage
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row with image on left and concept info on right
                    LayoutBuilder(
                      builder: (context, constraints) {
                        // Calculate max width: 50% of available width or 300px, whichever is smaller
                        final maxImageWidth = (constraints.maxWidth * 0.55).clamp(0.0, 300.0);
                        
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Topic icons column on left - same width as language flags
                            if (widget.item.topics.isNotEmpty)
                              SizedBox(
                                width: AppTypography.scaleFontSize(20), // Match language flag width
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    ...widget.item.topics.map((topic) {
                                      return Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Text(
                                          topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                                              ? topic['icon'] as String
                                              : '📁',
                                          style: TextStyle(fontSize: AppTypography.scaleFontSize(20)),
                                        ),
                                      );
                                    }).toList(),
                                  ],
                                ),
                              ),
                            if (widget.item.topics.isNotEmpty) const SizedBox(width: 10),
                            // Image - max 50% or 300px, 1:1 aspect ratio
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: maxImageWidth,
                              ),
                              child: AspectRatio(
                                aspectRatio: 1.0,
                                child: ConceptImageWidget(
                                  item: widget.item,
                                  onItemUpdated: (updatedItem) {
                                    widget.onItemUpdated?.call(updatedItem);
                                  },
                                  showEditButtons: true,
                                  onEditButtonsChanged: () {},
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Concept info and buttons on right - takes remaining space
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Concept info on top
                              if (widget.showConceptInfo &&
                                  (widget.item.conceptTerm != null ||
                                      widget.item.conceptDescription != null))
                                ConceptInfoWidget(
                                  item: widget.item,
                                ),
                              if (widget.showConceptInfo &&
                                  (widget.item.conceptTerm != null ||
                                      widget.item.conceptDescription != null))
                                const SizedBox(height: 8),
                              // Action buttons below
                              if (widget.showActionButtons &&
                                  (widget.onEdit != null || widget.onDelete != null))
                                DictionaryActionButtons(
                                  isEditing: false,
                                  onEdit: widget.onEdit ?? () {},
                                  onSave: () {},
                                  onCancel: () {},
                                  onRegenerate: null,
                                  onDelete: widget.onDelete,
                                ),
                            ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    // Language sections below both (full width)
                    if (_buildLanguageSections(context).isNotEmpty) ...[
                      const SizedBox(height: 18),
                      ..._buildLanguageSections(context),
                    ],
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Concept info on top
                    if (widget.showConceptInfo &&
                        (widget.item.conceptTerm != null ||
                            widget.item.conceptDescription != null))
                      ConceptInfoWidget(
                        item: widget.item,
                      ),
                    if (widget.showConceptInfo &&
                        (widget.item.conceptTerm != null ||
                            widget.item.conceptDescription != null))
                      const SizedBox(height: 12),
                    // Action buttons below concept info
                    if (widget.showActionButtons &&
                        (widget.onEdit != null || widget.onDelete != null))
                      DictionaryActionButtons(
                        isEditing: false,
                        onEdit: widget.onEdit ?? () {},
                        onSave: () {},
                        onCancel: () {},
                        onRegenerate: null,
                        onDelete: widget.onDelete,
                      ),
                    if (widget.showActionButtons &&
                        (widget.onEdit != null || widget.onDelete != null))
                      const SizedBox(height: 12),
                    // Language sections
                    ..._buildLanguageSections(context),
                  ],
                ),
        ),
      ),
    );
  }

  List<Widget> _buildLanguageSections(BuildContext context) {
    // Build sections for all visible languages in order
    // Show placeholders for missing cards
    final widgets = <Widget>[];
    
    // If languagesToShow is empty, fall back to showing all languages from the item's cards
    final languagesToDisplay = widget.languagesToShow.isNotEmpty 
        ? widget.languagesToShow 
        : widget.item.cards.map((c) => c.languageCode).toList();
    
    for (int i = 0; i < languagesToDisplay.length; i++) {
      final languageCode = languagesToDisplay[i];
      
      // Skip if language is not visible (only check if languageVisibility is not empty)
      if (widget.languageVisibility.isNotEmpty && widget.languageVisibility[languageCode] != true) {
        continue;
      }
      
      if (i > 0) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12.0),
            child: Divider(
              height: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
            ),
          ),
        );
      }
      
      // Check if lemma exists for this language
      final card = widget.item.getCardByLanguage(languageCode);
      
      if (card != null) {
        // Show lemma normally
        widgets.add(
          _buildLanguageSection(
            context,
            card: card,
            languageCode: languageCode,
          ),
        );
      } else {
        // Show placeholder for missing lemma
        widgets.add(
          _buildPlaceholderSection(
            context,
            languageCode: languageCode,
          ),
        );
      }
    }
    
    return widgets;
  }

  Widget _buildLanguageSection(
    BuildContext context, {
    required DictionaryCard card,
    required String languageCode,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlidableLemmaWidget(
          card: card,
          languageCode: languageCode,
          showDescription: widget.showDescription,
          showExtraInfo: widget.showExtraInfo,
          partOfSpeech: widget.item.partOfSpeech,
          onRegenerate: widget.onRegenerate != null
              ? () => widget.onRegenerate!(languageCode)
              : null,
          isRetrieving: widget.isRetrieving?[languageCode] ?? false,
        ),
        // Notes
        if (card.notes != null && card.notes!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    HtmlEntityDecoder.decode(card.notes!),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontStyle: FontStyle.italic,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPlaceholderSection(
    BuildContext context, {
    required String languageCode,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Language flag emoji
        Text(
          LanguageEmoji.getEmoji(languageCode),
          style: TextStyle(fontSize: AppTypography.scaleFontSize(20)),
        ),
        const SizedBox(width: 8),
        // Placeholder text
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5.0),
                child: Text(
                  'Lemma to be retrieved',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w400,
                    fontStyle: FontStyle.italic,
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Retrieve button - still visible for placeholders since there's no card to slide
        if (widget.onRegenerate != null)
          Padding(
            padding: const EdgeInsets.only(left: 8.0, top: 4.0),
            child: (widget.isRetrieving?[languageCode] ?? false)
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.6),
                      ),
                    ),
                  )
                : IconButton(
                    onPressed: () => widget.onRegenerate!(languageCode),
                    icon: const Icon(Icons.auto_awesome, size: 16),
                    style: IconButton.styleFrom(
                      foregroundColor: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                      backgroundColor:
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                      padding: const EdgeInsets.all(8),
                      minimumSize: const Size(32, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    tooltip: 'Retrieve lemma',
                  ),
          ),
      ],
    );
  }
}

