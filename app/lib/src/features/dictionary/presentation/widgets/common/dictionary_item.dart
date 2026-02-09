import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/utils/language_emoji.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/slidable_lemma_widget.dart';
import 'package:archipelago/src/common_widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/constants/app_typography.dart';

String _formatFutureDateOverview(DateTime? date) {
  if (date == null) return 'Not scheduled';
  final now = DateTime.now();
  final difference = date.difference(now);
  if (difference.isNegative) return 'Overdue';
  if (difference.inDays == 0) {
    if (difference.inHours == 0) {
      if (difference.inMinutes == 0) return 'Now';
      return 'in ${difference.inMinutes}m';
    }
    final hours = difference.inHours;
    final minutes = difference.inMinutes.remainder(60);
    if (minutes == 0) return 'in ${hours}h';
    return 'in ${hours}h ${minutes}m';
  } else if (difference.inDays == 1) {
    return 'Tomorrow';
  } else if (difference.inDays < 7) {
    return 'in ${difference.inDays}d';
  } else if (difference.inDays < 30) {
    final weeks = (difference.inDays / 7).floor();
    return weeks == 1 ? 'in 1 week' : 'in $weeks weeks';
  } else if (difference.inDays < 365) {
    final months = (difference.inDays / 30).floor();
    return months == 1 ? 'in 1 month' : 'in $months months';
  } else {
    final years = (difference.inDays / 365).floor();
    return years == 1 ? 'in 1 year' : 'in $years years';
  }
}

/// Compact concept info for dictionary overview: topic icons, attribution/date, phrase, bin info (learning language only).
class _OverviewConceptInfo extends StatelessWidget {
  final PairedDictionaryItem item;
  final String? targetLanguageCode;

  const _OverviewConceptInfo({required this.item, this.targetLanguageCode});

  @override
  Widget build(BuildContext context) {
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
    );
    final bodyStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
    );
    // Only show bin info for the learning (target) language.
    final binLines = <String>[];
    if (targetLanguageCode != null && targetLanguageCode!.isNotEmpty) {
      final card = item.getCardByLanguage(targetLanguageCode!);
      if (card != null) {
        final hasUserData = card.userLemmaId != null;
        final bin = card.leitnerBin?.toString() ?? (hasUserData ? '0' : 'NA');
        final next = hasUserData ? _formatFutureDateOverview(card.nextReviewAt) : 'NA';
        if (bin != 'NA') {
          binLines.add('Bin $bin · review $next');
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // First line: all topic icons horizontally
        if (item.topics.isNotEmpty)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: item.topics.map<Widget>((topic) {
              final icon = topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                  ? topic['icon'] as String
                  : '📁';
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  icon,
                  style: TextStyle(fontSize: AppTypography.scaleFontSize(16)),
                ),
              );
            }).toList(),
          ),
        // Second line: attribution (or date if missing)
        if ((item.conceptAttribution != null && item.conceptAttribution!.trim().isNotEmpty) ||
            item.photoCreatedAt != null) ...[
          const SizedBox(height: 4),
          Text(
            (item.conceptAttribution != null && item.conceptAttribution!.trim().isNotEmpty)
                ? item.conceptAttribution!.trim()
                : DateFormat('dd-MM-yyyy').format(item.photoCreatedAt!),
            style: mutedStyle,
            softWrap: true,
          ),
        ],
        // Third line: phrase (concept term)
        if (item.conceptTerm != null && item.conceptTerm!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(item.conceptTerm!, style: bodyStyle, softWrap: true),
        ],
        if (binLines.isNotEmpty) ...[
          const SizedBox(height: 4),
          ...binLines.map((line) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(line, style: bodyStyle, softWrap: true),
              )),
        ],
      ],
    );
  }
}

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
  final int? currentUserId; // Current logged-in user ID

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
    this.currentUserId,
  });

  @override
  State<DictionaryItemWidget> createState() => _DictionaryItemWidgetState();
}

class _DictionaryItemWidgetState extends State<DictionaryItemWidget> {

  @override
  Widget build(BuildContext context) {
    // Check if screen is small (typically phones)
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmallScreen = screenWidth < 600;
    
    final cardContent = Container(
      margin: isSmallScreen 
          ? EdgeInsets.zero 
          : const EdgeInsets.symmetric(horizontal: 16.0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: isSmallScreen 
            ? BorderRadius.zero 
            : BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: isSmallScreen
            ? []
            : [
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
                                  showEditButtons: false,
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
                                  if (widget.showConceptInfo)
                                    _OverviewConceptInfo(item: widget.item, targetLanguageCode: widget.targetLanguageCode),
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
                    if (widget.showConceptInfo)
                      _OverviewConceptInfo(item: widget.item, targetLanguageCode: widget.targetLanguageCode),
                    if (widget.showConceptInfo)
                      const SizedBox(height: 12),
                    // Language sections
                    ..._buildLanguageSections(context),
                  ],
                ),
      ),
    );

    final wrappedCard = widget.onTap != null
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: cardContent,
          )
        : cardContent;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12.0),
      child: wrappedCard,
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

