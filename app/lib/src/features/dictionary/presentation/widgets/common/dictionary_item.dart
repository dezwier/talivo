import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_logged_out_dummy.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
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
  final Function(PairedDictionaryItem)? onItemUpdated;
  final int? currentUserId; // Current logged-in user ID
  final GlobalKey? tutorialCardKey;
  final GlobalKey? tutorialConceptInfoKey;
  final GlobalKey? tutorialLemmasKey;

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
    this.onItemUpdated,
    this.currentUserId,
    this.tutorialCardKey,
    this.tutorialConceptInfoKey,
    this.tutorialLemmasKey,
  });

  @override
  State<DictionaryItemWidget> createState() => _DictionaryItemWidgetState();
}

class _DictionaryItemWidgetState extends State<DictionaryItemWidget> {

  @override
  Widget build(BuildContext context) {
    // Same horizontal margin (from list padding) and corner radius as create / topic islands
    final cardContent = Container(
      margin: EdgeInsets.zero,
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
                    _wrapConceptInfo(
                      LayoutBuilder(
                        builder: (context, constraints) {
                          // Calculate max width: 50% of available width or 300px, whichever is smaller
                          final maxImageWidth = (constraints.maxWidth * 0.55).clamp(0.0, 300.0);
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Image - max 50% or 300px, 1:1 aspect ratio (dummy card uses asset)
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: maxImageWidth,
                                ),
                                child: AspectRatio(
                                  aspectRatio: 1.0,
                                  child: widget.item.conceptId == 0
                                      ? _buildDummyCardImage(context)
                                      : ConceptImageWidget(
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
                    ),
                    // Language sections below both (full width)
                    if (_buildLanguageSections(context).isNotEmpty) ...[
                      const SizedBox(height: 18),
                      ..._wrapLemmas(_buildLanguageSections(context)),
                    ],
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.showConceptInfo)
                      _wrapConceptInfo(
                        _OverviewConceptInfo(item: widget.item, targetLanguageCode: widget.targetLanguageCode),
                      ),
                    if (widget.showConceptInfo)
                      const SizedBox(height: 12),
                    // Language sections
                    ..._wrapLemmas(_buildLanguageSections(context)),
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

    final result = widget.tutorialCardKey != null
        ? RepaintBoundary(key: widget.tutorialCardKey, child: wrappedCard)
        : wrappedCard;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: result,
    );
  }

  Widget _buildDummyCardImage(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image.asset(
        dictionaryLoggedOutDummyImageAsset,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      ),
    );
  }

  Widget _wrapConceptInfo(Widget child) {
    if (widget.tutorialConceptInfoKey == null) return child;
    return RepaintBoundary(key: widget.tutorialConceptInfoKey, child: child);
  }

  List<Widget> _wrapLemmas(List<Widget> children) {
    if (widget.tutorialLemmasKey == null) return children;
    return [
      RepaintBoundary(
        key: widget.tutorialLemmasKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    ];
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
    final isNative = languageCode.toLowerCase() == (widget.sourceLanguageCode?.toLowerCase() ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlidableLemmaWidget(
          card: card,
          languageCode: languageCode,
          showDescription: widget.showDescription && !isNative,
          showExtraInfo: widget.showExtraInfo && !isNative,
          showAudio: !isNative,
          enableSlidable: false,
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
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: LanguageFlagWidget(
            languageCode: languageCode,
            size: 18,
          ),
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
      ],
    );
  }
}

