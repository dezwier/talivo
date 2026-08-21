import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_drawer.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_visuals.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Horizontally scrollable grammar tags with edge fades when the list overflows.
class DictionaryItemFadingTagsRow extends StatefulWidget {
  final List<DictionaryCardGrammarTag> sortedTags;
  final String learningLanguageCode;
  final double Function(double confidenceScore) badgeOpacityFromConfidence;
  final String Function(String title) badgeTitleWithEllipsis;

  const DictionaryItemFadingTagsRow({
    super.key,
    required this.sortedTags,
    required this.learningLanguageCode,
    required this.badgeOpacityFromConfidence,
    required this.badgeTitleWithEllipsis,
  });

  @override
  State<DictionaryItemFadingTagsRow> createState() =>
      _DictionaryItemFadingTagsRowState();
}

class _DictionaryItemFadingTagsRowState
    extends State<DictionaryItemFadingTagsRow> {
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
    if (showLeftFade == _showLeftFade && showRightFade == _showRightFade) return;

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
                final user = context.read<AuthProvider>().currentUser;
                final nativeCode = user?.langNative;
                final canOpen = nativeCode != null && nativeCode.trim().isNotEmpty;
                final colorScheme = Theme.of(context).colorScheme;
                final cefrLabel = tag.cefr?.trim();
                final useCefrPrimary = tag.isPrimary &&
                    cefrLabel != null &&
                    cefrLabel.isNotEmpty;
                late final Color bg;
                late final Color fg;
                if (useCefrPrimary) {
                  bg = grammarCatalogCefrPastelBg(cefrLabel, colorScheme);
                  fg = bg.computeLuminance() < 0.4
                      ? Colors.white
                      : colorScheme.onSurface;
                } else {
                  bg = colorScheme.onSurface.withValues(
                    alpha: widget.badgeOpacityFromConfidence(tag.confidenceScore),
                  );
                  fg = colorScheme.onSurface;
                }
                return InkWell(
                  onTap: canOpen
                      ? () => showGrammarArticleDrawer(
                            context: context,
                            grammarCatalogId: tag.grammarCatalogId,
                            nativeLanguageCode: nativeCode.trim().toLowerCase(),
                            learningLanguageCode: widget.learningLanguageCode,
                            userId: user?.id,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      widget.badgeTitleWithEllipsis(tag.title),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: fg,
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
                        colors: [fadeColor, fadeColor.withValues(alpha: 0)],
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
                        colors: [fadeColor, fadeColor.withValues(alpha: 0)],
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
