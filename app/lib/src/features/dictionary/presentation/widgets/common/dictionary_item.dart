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
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_drawer.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:provider/provider.dart';

/// Compact concept info for dictionary overview: topic icons and attribution/date.
class _OverviewConceptInfo extends StatelessWidget {
  final PairedDictionaryItem item;
  final bool compact;
  final Color? textColor;

  const _OverviewConceptInfo({
    required this.item,
    this.compact = false,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final mutedStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
          color: (textColor ?? Theme.of(context).colorScheme.onSurface)
              .withValues(alpha: compact ? 0.88 : 0.5),
        );
    return Column(
      crossAxisAlignment:
          compact ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // First line: attribution (or date if missing)
        if ((item.conceptAttribution != null &&
                item.conceptAttribution!.trim().isNotEmpty) ||
            item.photoCreatedAt != null) ...[
          SizedBox(height: compact ? 2 : 4),
          Text(
            (item.conceptAttribution != null &&
                    item.conceptAttribution!.trim().isNotEmpty)
                ? item.conceptAttribution!.trim()
                : DateFormat('dd-MM-yyyy').format(item.photoCreatedAt!),
            style: mutedStyle,
            textAlign: compact ? TextAlign.right : TextAlign.start,
            maxLines: compact ? 2 : null,
            overflow: compact ? TextOverflow.ellipsis : TextOverflow.visible,
            softWrap: true,
          ),
        ],
        // Second line: topic icons
        if (item.topics.isNotEmpty) ...[
          SizedBox(height: compact ? 4 : 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment:
                compact ? MainAxisAlignment.end : MainAxisAlignment.start,
            children: item.topics.map<Widget>((topic) {
              final icon =
                  topic['icon'] != null && (topic['icon'] as String).isNotEmpty
                      ? topic['icon'] as String
                      : '📁';
              return Padding(
                padding: EdgeInsets.only(right: compact ? 4 : 6),
                child: Text(
                  icon,
                  style: TextStyle(
                    fontSize: AppTypography.scaleFontSize(compact ? 14 : 16),
                  ),
                ),
              );
            }).toList(),
          ),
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
  // Adjust this to control how much of the image height is faded at bottom.
  static const double _imageBottomFadePortion = 0.1;
  static const List<double> _imageBottomFadeStopFactors = [
    0.0,
    0.10,
    0.2333,
    0.3667,
    0.50,
    0.6333,
    0.7667,
    0.88,
    0.9667,
    1.0,
  ];
  bool _showEditCogOverlay = false;

  bool get _canShowEditCog =>
      widget.onEdit != null && widget.item.conceptId != 0 && widget.showImage;

  void _showEditOverlay() {
    if (!_canShowEditCog || _showEditCogOverlay) return;
    setState(() => _showEditCogOverlay = true);
  }

  void _hideEditOverlay() {
    if (!_showEditCogOverlay) return;
    setState(() => _showEditCogOverlay = false);
  }

  void _openEditFromOverlay() {
    _hideEditOverlay();
    widget.onEdit?.call();
  }

  @override
  void didUpdateWidget(covariant DictionaryItemWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.conceptId != widget.item.conceptId && _showEditCogOverlay) {
      _showEditCogOverlay = false;
    }
  }

  double _badgeOpacityFromConfidence(double confidenceScore) {
    final clamped = confidenceScore.clamp(0.0, 1.0);
    return 0.12 + (clamped * 0.06);
  }

  String _badgeTitleWithEllipsis(String title) {
    final trimmed = title.trim();
    if (trimmed.length <= 50) return trimmed;
    return '${trimmed.substring(0, 50)}...';
  }

  Widget _buildGrammarTagsRow(
    BuildContext context, {
    required List<DictionaryCardGrammarTag> grammarTags,
    required String learningLanguageCode,
  }) {
    final sortedTags = [...grammarTags]
      ..sort((a, b) => b.confidenceScore.compareTo(a.confidenceScore));
    return _FadingHorizontalTagsRow(
      sortedTags: sortedTags,
      learningLanguageCode: learningLanguageCode,
      badgeOpacityFromConfidence: _badgeOpacityFromConfidence,
      badgeTitleWithEllipsis: _badgeTitleWithEllipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sourceSection =
        widget.showImage ? _buildSourceSection(context) : null;
    final languageSections = widget.showImage
        ? _buildLanguageSections(context, includeSourceLanguage: false)
        : _buildLanguageSections(context);

    // Same horizontal margin (from list padding) and corner radius as create / topic islands
    final cardContent = Container(
      margin: EdgeInsets.zero,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.15),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: widget.showImage
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 1.0,
                    child: _buildCollectorImage(context),
                  ),
                  if (sourceSection != null) ...[
                    const SizedBox(height: 8),
                    sourceSection,
                  ],
                  if (languageSections.isNotEmpty) ...[
                    if (sourceSection != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10.0),
                        child: Divider(
                          height: 1,
                          thickness: 1,
                          color: Theme.of(context)
                              .colorScheme
                              .outline
                              .withValues(alpha: 0.2),
                        ),
                      ),
                    const SizedBox(height: 0),
                    ..._wrapLemmas(languageSections),
                  ],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.showConceptInfo)
                    _wrapConceptInfo(
                      _OverviewConceptInfo(item: widget.item),
                    ),
                  if (widget.showConceptInfo) const SizedBox(height: 12),
                  // Language sections
                  ..._wrapLemmas(languageSections),
                ],
              ),
      ),
    );

    final wrappedCard = (widget.onTap != null || _canShowEditCog)
        ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _hideEditOverlay();
              widget.onTap?.call();
            },
            onLongPress: _showEditOverlay,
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

  Widget _buildCollectorImage(BuildContext context) {
    final fadeColor = Theme.of(context).colorScheme.surface;
    final fadeStops = _imageBottomFadeStopFactors
        .map((factor) => factor * _imageBottomFadePortion)
        .toList(growable: false);

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        children: [
          Positioned.fill(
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
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      fadeColor,
                      fadeColor.withValues(alpha: 0.96),
                      fadeColor.withValues(alpha: 0.86),
                      fadeColor.withValues(alpha: 0.70),
                      fadeColor.withValues(alpha: 0.50),
                      fadeColor.withValues(alpha: 0.32),
                      fadeColor.withValues(alpha: 0.18),
                      fadeColor.withValues(alpha: 0.08),
                      fadeColor.withValues(alpha: 0.02),
                      fadeColor.withValues(alpha: 0),
                    ],
                    stops: fadeStops,
                  ),
                ),
              ),
            ),
          ),
          if (widget.showConceptInfo)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(1.0, -1.0),
                      radius: 0.72,
                      colors: [
                        Theme.of(context)
                            .colorScheme
                            .scrim
                            .withValues(alpha: 0.66),
                        Theme.of(context)
                            .colorScheme
                            .scrim
                            .withValues(alpha: 0.34),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.24, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          if (widget.showConceptInfo)
            Positioned(
              top: 6,
              right: 6,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: _wrapConceptInfo(
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                    child: _OverviewConceptInfo(
                      item: widget.item,
                      compact: true,
                      textColor: Colors.white.withValues(alpha: 0.96),
                    ),
                  ),
                ),
              ),
            ),
          if (_showEditCogOverlay)
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _hideEditOverlay,
                child: Center(
                  child: Material(
                    color: Theme.of(context)
                        .colorScheme
                        .surface
                        .withValues(alpha: 0.94),
                    shape: const CircleBorder(),
                    elevation: 8,
                    shadowColor: Colors.black.withValues(alpha: 0.35),
                    child: InkWell(
                      onTap: _openEditFromOverlay,
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: 64,
                        height: 64,
                        child: Icon(
                          Icons.settings_rounded,
                          size: 30,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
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

  Widget? _buildSourceSection(BuildContext context) {
    final sourceCode = widget.sourceLanguageCode;
    if (sourceCode == null || sourceCode.trim().isEmpty) return null;
    final normalizedSourceCode = sourceCode.trim().toLowerCase();
    final sourceCard = widget.item.getCardByLanguage(sourceCode.trim()) ??
        widget.item.getCardByLanguage(normalizedSourceCode);
    if (sourceCard == null) return null;
    if (widget.languageVisibility.isNotEmpty &&
        widget.languageVisibility[sourceCode.trim()] != true &&
        widget.languageVisibility[normalizedSourceCode] != true) {
      return null;
    }
    return _buildLanguageSection(
      context,
      card: sourceCard,
      languageCode: sourceCard.languageCode,
      forceMutedTitle: true,
    );
  }

  List<Widget> _buildLanguageSections(BuildContext context,
      {bool includeSourceLanguage = true}) {
    // Build sections for all visible languages in order
    // Show placeholders for missing cards
    final widgets = <Widget>[];

    // If languagesToShow is empty, fall back to showing all languages from the item's cards
    final languagesToDisplay = widget.languagesToShow.isNotEmpty
        ? widget.languagesToShow
        : widget.item.cards.map((c) => c.languageCode).toList();

    var renderedCount = 0;
    for (int i = 0; i < languagesToDisplay.length; i++) {
      final languageCode = languagesToDisplay[i];
      final normalizedLanguageCode = languageCode.toLowerCase();
      final normalizedSourceCode =
          widget.sourceLanguageCode?.toLowerCase() ?? '';

      if (!includeSourceLanguage &&
          normalizedLanguageCode == normalizedSourceCode) {
        continue;
      }

      // Skip if language is not visible (only check if languageVisibility is not empty)
      if (widget.languageVisibility.isNotEmpty &&
          widget.languageVisibility[languageCode] != true) {
        continue;
      }

      if (renderedCount > 0) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12.0),
            child: Divider(
              height: 1,
              thickness: 1,
              color:
                  Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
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
        renderedCount += 1;
      } else {
        // Show placeholder for missing lemma
        widgets.add(
          _buildPlaceholderSection(
            context,
            languageCode: languageCode,
          ),
        );
        renderedCount += 1;
      }
    }

    return widgets;
  }

  Widget _buildLanguageSection(
    BuildContext context, {
    required DictionaryCard card,
    required String languageCode,
    bool forceMutedTitle = false,
  }) {
    final isNative = languageCode.toLowerCase() ==
        (widget.sourceLanguageCode?.toLowerCase() ?? '');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlidableLemmaWidget(
          card: card,
          languageCode: languageCode,
          showDescription: widget.showDescription && !isNative,
          showExtraInfo: widget.showExtraInfo && !isNative,
          mutedTitle: forceMutedTitle || (widget.showImage && isNative),
          showGrammarTags: false,
          showAudio: !isNative,
          enableSlidable: false,
        ),
        if (!isNative && card.grammarTags.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildGrammarTagsRow(
            context,
            grammarTags: card.grammarTags,
            learningLanguageCode: languageCode,
          ),
        ],
        // Notes
        if (card.notes != null && card.notes!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    HtmlEntityDecoder.decode(card.notes!),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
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
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.5),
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

class _FadingHorizontalTagsRow extends StatefulWidget {
  final List<DictionaryCardGrammarTag> sortedTags;
  final String learningLanguageCode;
  final double Function(double confidenceScore) badgeOpacityFromConfidence;
  final String Function(String title) badgeTitleWithEllipsis;

  const _FadingHorizontalTagsRow({
    required this.sortedTags,
    required this.learningLanguageCode,
    required this.badgeOpacityFromConfidence,
    required this.badgeTitleWithEllipsis,
  });

  @override
  State<_FadingHorizontalTagsRow> createState() => _FadingHorizontalTagsRowState();
}

class _FadingHorizontalTagsRowState extends State<_FadingHorizontalTagsRow> {
  static const double _fadeWidth = 10;
  final ScrollController _scrollController = ScrollController();
  bool _showLeftFade = false;
  bool _showRightFade = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateFades);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFades());
  }

  void _updateFades() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;

    final showLeftFade = position.pixels > 0.5;
    final showRightFade = position.pixels < (position.maxScrollExtent - 0.5);

    if (showLeftFade == _showLeftFade && showRightFade == _showRightFade) {
      return;
    }

    setState(() {
      _showLeftFade = showLeftFade;
      _showRightFade = showRightFade;
    });
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_updateFades)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fadeColor = Theme.of(context).colorScheme.surface;

    return SizedBox(
      height: 18,
      child: ClipRect(
        child: Stack(
          children: [
            ListView.separated(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              itemCount: widget.sortedTags.length,
              separatorBuilder: (context, separatorIndex) =>
                  const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final tag = widget.sortedTags[index];
                final nativeCode =
                    context.read<AuthProvider>().currentUser?.langNative;
                final canOpen =
                    nativeCode != null && nativeCode.trim().isNotEmpty;
                final bg = Theme.of(context).colorScheme.onSurface.withValues(
                      alpha: widget.badgeOpacityFromConfidence(
                        tag.confidenceScore,
                      ),
                    );
                return InkWell(
                  onTap: canOpen
                      ? () => showGrammarArticleDrawer(
                            context: context,
                            grammarCatalogId: tag.grammarCatalogId,
                            nativeLanguageCode: nativeCode.trim().toLowerCase(),
                            learningLanguageCode: widget.learningLanguageCode,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.badgeTitleWithEllipsis(tag.title),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            height: 1.05,
                          ),
                    ),
                  ),
                );
              },
            ),
            if (_showLeftFade)
              Positioned(
                top: 0,
                bottom: 0,
                left: 0,
                width: _fadeWidth,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          fadeColor,
                          fadeColor.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (_showRightFade)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: _fadeWidth,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                        colors: [
                          fadeColor,
                          fadeColor.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
