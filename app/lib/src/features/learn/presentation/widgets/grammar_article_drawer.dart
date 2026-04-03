import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_read_host.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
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
  VoidCallback? onReadingStopped,
  ValueChanged<bool>? onFavoriteChanged,
  GrammarCatalogFeature? nextFeature,
  VoidCallback? onGoToNextArticle,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (ctx) {
      final sheet = DraggableSheetWrapper(
        childBuilder: (scrollController) => GrammarArticleDrawerView(
          article: article,
          feature: feature,
          taggedLemmas: taggedLemmas,
          isLoadingTaggedLemmas: isLoadingTaggedLemmas,
          learningLanguageCode: learningLanguageCode,
          nativeLanguageCode: nativeLanguageCode,
          scrollController: scrollController,
          nextFeature: nextFeature,
          onGoToNextArticle: onGoToNextArticle,
          onFavoriteChanged: onFavoriteChanged,
        ),
      );
      if (article.id <= 0) {
        return sheet;
      }
      return GrammarArticleReadHost(
        grammarArticleId: article.id,
        onReadingStopped: onReadingStopped,
        child: sheet,
      );
    },
  );
}

// --- Shared chip styling (used by sheet body + nested-route AppBar) ---

String _grammarToTitleCase(String input) {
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

IconData _grammarCategoryIcon(String categoryLabel) {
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

Color _grammarCefrPastelBg(ColorScheme colorScheme, String cefr) {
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

Color _grammarCategoryPastelBg(ColorScheme colorScheme, String categoryLabel) {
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

Color _grammarOnPastelBg(Color bg, ColorScheme colorScheme) {
  return bg.computeLuminance() < 0.4 ? Colors.white : colorScheme.onSurface;
}

/// Category + CEFR chips for grammar article chrome.
Widget _grammarMetaChipsWrap(
  BuildContext context,
  ThemeData theme,
  GrammarCatalogFeature? feature, {
  bool compact = false,
  bool isRead = false,
}) {
  String? categoryLabel;
  if (feature != null) {
    final parts = feature.name.split('.');
    categoryLabel = parts.isNotEmpty
        ? _grammarToTitleCase(parts.first.replaceAll('_', ' '))
        : null;
  }

  final cefrBg = feature != null
      ? _grammarCefrPastelBg(theme.colorScheme, feature.cefr)
      : theme.colorScheme.surfaceContainerHighest;
  final cefrOnBg = _grammarOnPastelBg(cefrBg, theme.colorScheme);
  final categoryBg = categoryLabel != null
      ? _grammarCategoryPastelBg(theme.colorScheme, categoryLabel)
      : theme.colorScheme.surfaceContainerHighest;
  final categoryOnBg = _grammarOnPastelBg(categoryBg, theme.colorScheme);

  final labelStyle = theme.textTheme.labelSmall?.copyWith(
    fontWeight: FontWeight.w800,
  );
  final cefrLabelStyle = theme.textTheme.labelSmall?.copyWith(
    fontWeight: FontWeight.w900,
  );

  final wrap = Wrap(
    spacing: compact ? 6 : 8,
    runSpacing: compact ? 4 : 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (categoryLabel != null)
        Chip(
          visualDensity:
              compact ? VisualDensity.compact : VisualDensity.standard,
          materialTapTargetSize: compact
              ? MaterialTapTargetSize.shrinkWrap
              : MaterialTapTargetSize.padded,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 4 : 4,
            vertical: compact ? 0 : 0,
          ),
          backgroundColor: categoryBg,
          avatar: Icon(
            _grammarCategoryIcon(categoryLabel),
            size: compact ? 16 : 18,
          ),
          label: Text(
            categoryLabel,
            style: labelStyle?.copyWith(
              color: categoryOnBg,
              fontSize: compact ? 11.5 : null,
              height: compact ? 1.1 : null,
            ),
          ),
          side: BorderSide.none,
        ),
      if (feature != null)
        Chip(
          visualDensity:
              compact ? VisualDensity.compact : VisualDensity.standard,
          materialTapTargetSize: compact
              ? MaterialTapTargetSize.shrinkWrap
              : MaterialTapTargetSize.padded,
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 5 : 6,
            vertical: compact ? 0 : 0,
          ),
          backgroundColor: cefrBg,
          label: Text(
            feature.cefr,
            style: cefrLabelStyle?.copyWith(
              color: cefrOnBg,
              fontSize: compact ? 11.5 : null,
              height: compact ? 1.1 : null,
            ),
          ),
          side: BorderSide.none,
        ),
    ],
  );
  if (isRead) {
    return Opacity(opacity: 0.45, child: wrap);
  }
  return wrap;
}

/// Actions below the article: favorites toggle and optional next catalog item (API step order).
class GrammarArticleActionsBar extends StatefulWidget {
  const GrammarArticleActionsBar({
    super.key,
    required this.article,
    required this.feature,
    this.nextFeature,
    this.onGoToNextArticle,
    this.onFavoriteChanged,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final GrammarCatalogFeature? nextFeature;
  final VoidCallback? onGoToNextArticle;
  final ValueChanged<bool>? onFavoriteChanged;

  @override
  State<GrammarArticleActionsBar> createState() =>
      _GrammarArticleActionsBarState();
}

class _GrammarArticleActionsBarState extends State<GrammarArticleActionsBar> {
  late bool _favorite;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _favorite = widget.feature?.articleFavorite ?? false;
  }

  @override
  void didUpdateWidget(covariant GrammarArticleActionsBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.article.id != widget.article.id ||
        oldWidget.feature?.id != widget.feature?.id ||
        oldWidget.feature?.articleFavorite !=
            widget.feature?.articleFavorite) {
      setState(() {
        _favorite = widget.feature?.articleFavorite ?? false;
      });
    }
  }

  Future<void> _onToggleFavorite() async {
    if (_busy || widget.article.id <= 0 || widget.feature == null) return;
    final next = !_favorite;
    setState(() {
      _busy = true;
      _favorite = next;
    });
    await GrammarCatalogService.setArticleFavorite(
      grammarArticleId: widget.article.id,
      isFavorite: next,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    widget.onFavoriteChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final showFavorite = auth.isLoggedIn &&
        widget.article.id > 0 &&
        widget.feature != null;
    final showNext =
        widget.nextFeature != null && widget.onGoToNextArticle != null;

    if (!showFavorite && !showNext) {
      return const SizedBox.shrink();
    }

    final actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    final onSurface = theme.colorScheme.onSurface;

    Widget bar = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showFavorite) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              shape: actionShape,
              foregroundColor: onSurface,
            ),
            onPressed: _busy ? null : _onToggleFavorite,
            icon: Icon(
              _favorite ? Icons.star_rounded : Icons.star_outline_rounded,
              color: _favorite ? const Color(0xFFFFC107) : null,
            ),
            label: Text(
              _favorite
                  ? l10n.grammarArticleButtonsRemoveFromFavorites
                  : l10n.grammarArticleButtonsAddToFavorites,
            ),
          ),
        ],
        if (showFavorite && showNext) const SizedBox(height: 10),
        if (showNext)
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              shape: actionShape,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              foregroundColor: onSurface,
            ),
            onPressed: widget.onGoToNextArticle,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l10n.grammarArticleButtonsNextArticle),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.grammarArticleButtonsNextArticleCaption(
                    widget.nextFeature!.articleTitle.isEmpty
                        ? widget.nextFeature!.name
                        : widget.nextFeature!.articleTitle,
                  ),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: bar,
    );
  }
}

/// Pushed inside the grammar [Navigator] (slide from right); back returns to the catalog list.
class GrammarArticleRoutePage extends StatelessWidget {
  const GrammarArticleRoutePage({
    super.key,
    required this.article,
    required this.feature,
    required this.taggedLemmas,
    required this.isLoadingTaggedLemmas,
    required this.learningLanguageCode,
    required this.nativeLanguageCode,
    this.grammarNavigator,
    this.onReadingStopped,
    this.onFavoriteChanged,
    this.nextFeature,
    this.onGoToNextArticle,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  /// Nested grammar stack that pushed this route — [NavigatorState.pop] matches the swipe.
  final NavigatorState? grammarNavigator;
  final VoidCallback? onReadingStopped;
  final ValueChanged<bool>? onFavoriteChanged;
  final GrammarCatalogFeature? nextFeature;
  final VoidCallback? onGoToNextArticle;

  @override
  Widget build(BuildContext context) {
    void popArticle() {
      final nav = grammarNavigator;
      if (nav != null) {
        nav.pop();
        return;
      }
      Navigator.of(context, rootNavigator: false).pop();
    }

    final theme = Theme.of(context);

    final body = Material(
      color: theme.colorScheme.surface,
      child: GrammarArticleDrawerView(
        article: article,
        feature: feature,
        taggedLemmas: taggedLemmas,
        isLoadingTaggedLemmas: isLoadingTaggedLemmas,
        learningLanguageCode: learningLanguageCode,
        nativeLanguageCode: nativeLanguageCode,
        isInlineNavigator: true,
        nextFeature: nextFeature,
        onGoToNextArticle: onGoToNextArticle,
        onFavoriteChanged: onFavoriteChanged,
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _InlineDragToPop(
        onPop: popArticle,
        child: article.id <= 0
            ? body
            : GrammarArticleReadHost(
                grammarArticleId: article.id,
                onReadingStopped: onReadingStopped,
                child: body,
              ),
      ),
    );
  }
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
    this.isInlineNavigator = false,
    this.nextFeature,
    this.onGoToNextArticle,
    this.onFavoriteChanged,
  });

  final GrammarArticle article;
  final GrammarCatalogFeature? feature;
  final List<GrammarTaggedLemma> taggedLemmas;
  final bool isLoadingTaggedLemmas;
  final String? learningLanguageCode;
  final String? nativeLanguageCode;
  final ScrollController? scrollController;
  /// Sheet chrome (handle, top radius) vs full-page scroll in nested [Navigator] route.
  final bool isInlineNavigator;
  final GrammarCatalogFeature? nextFeature;
  final VoidCallback? onGoToNextArticle;
  final ValueChanged<bool>? onFavoriteChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final scrollableArticleContent = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isInlineNavigator) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: _grammarMetaChipsWrap(
              context,
              theme,
              feature,
              isRead: article.articleRead,
            ),
          ),
          const SizedBox(height: 12),
        ],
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
        GrammarArticleActionsBar(
          article: article,
          feature: feature,
          nextFeature: nextFeature,
          onGoToNextArticle: onGoToNextArticle,
          onFavoriteChanged: onFavoriteChanged,
        ),
        const SizedBox(height: 48),
      ],
    );

    if (isInlineNavigator) {
      return SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: scrollableArticleContent,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;

        const sheetPadding = EdgeInsets.fromLTRB(16, 8, 16, 16);

        const borderRadius = BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        );

        final chipWrap = _grammarMetaChipsWrap(
          context,
          theme,
          feature,
          isRead: article.articleRead,
        );

        final tagsAndChipsRow = Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: chipWrap),
          ],
        );

        final articleBody = Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: borderRadius,
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            padding: sheetPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isInlineNavigator) ...[
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 8),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                tagsAndChipsRow,
                const SizedBox(height: 10),
                scrollableArticleContent,
              ],
            ),
          ),
        );
        return articleBody;
      },
    );
  }
}

/// Horizontal swipe toward “back” pops the nested route; drag offset follows the finger and
/// eases back if the threshold is not met. The whole [child] (tags + article) translates
/// together; horizontal drag works from the edge or anywhere on the page.
class _InlineDragToPop extends StatefulWidget {
  const _InlineDragToPop({
    required this.onPop,
    required this.child,
  });

  final VoidCallback onPop;
  final Widget child;

  @override
  State<_InlineDragToPop> createState() => _InlineDragToPopState();
}

class _InlineDragToPopState extends State<_InlineDragToPop>
    with SingleTickerProviderStateMixin {
  double _dragTowardBack = 0;
  double _visualDx = 0;
  double _snapFrom = 0;
  late AnimationController _snapController;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _snapController.addListener(_onSnapTick);
  }

  void _onSnapTick() {
    if (!mounted) return;
    setState(() {
      final t = Curves.easeOutCubic.transform(_snapController.value);
      _visualDx = lerpDouble(_snapFrom, 0, t) ?? 0;
    });
  }

  @override
  void dispose() {
    _snapController.removeListener(_onSnapTick);
    _snapController.dispose();
    super.dispose();
  }

  double _maxDx(BuildContext context) => MediaQuery.sizeOf(context).width;

  void _stopSnap() {
    if (_snapController.isAnimating) {
      _snapController.stop();
    }
  }

  void _snapBack() {
    _snapFrom = _visualDx;
    if (_snapFrom <= 0) return;
    final w = MediaQuery.sizeOf(context).width;
    final ms = (220 * _snapFrom / w).round().clamp(120, 360);
    _snapController.duration = Duration(milliseconds: ms);
    _snapController
      ..reset()
      ..forward();
  }

  void _handleEnd(DragEndDetails details) {
    final width = MediaQuery.sizeOf(context).width;
    final v = details.primaryVelocity ?? 0;
    const velThreshold = 400.0;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final fastEnough = rtl ? v < -velThreshold : v > velThreshold;
    // Drawer-like: dismiss if flung back or dragged past ~22% of screen width.
    final farEnough =
        _visualDx > width * 0.22 || _dragTowardBack > width * 0.18;
    if (fastEnough || farEnough) {
      widget.onPop();
    } else {
      _snapBack();
    }
    _dragTowardBack = 0;
  }

  void _handleCancel() {
    _dragTowardBack = 0;
    if (_visualDx > 0) {
      _snapBack();
    }
  }

  double _offsetSign() {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return rtl ? -1.0 : 1.0;
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final maxDx = _maxDx(context);
    return Transform.translate(
      offset: Offset(_offsetSign() * _visualDx, 0),
      child: GestureDetector(
        dragStartBehavior: DragStartBehavior.start,
        onHorizontalDragStart: (_) {
          _stopSnap();
          _dragTowardBack = 0;
        },
        onHorizontalDragUpdate: (details) {
          _stopSnap();
          final d = details.primaryDelta ?? 0;
          if (rtl) {
            if (d < 0) {
              _dragTowardBack += -d;
              setState(() {
                _visualDx = (_visualDx - d).clamp(0.0, maxDx);
              });
            }
          } else {
            if (d > 0) {
              _dragTowardBack += d;
              setState(() {
                _visualDx = (_visualDx + d).clamp(0.0, maxDx);
              });
            }
          }
        },
        onHorizontalDragEnd: _handleEnd,
        onHorizontalDragCancel: _handleCancel,
        behavior: HitTestBehavior.deferToChild,
        child: widget.child,
      ),
    );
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
    required this.captionStyle,
    required this.onTap,
  });

  final int conceptId;
  final String term;
  final TextStyle? captionStyle;
  final VoidCallback? onTap;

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
