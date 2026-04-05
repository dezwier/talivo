import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_article_drawer.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:provider/provider.dart';

class LanguageLemmaWidget extends StatefulWidget {
  final DictionaryCard card;
  final String languageCode;
  final bool showDescription;
  final bool showExtraInfo;
  final bool mutedTitle;
  final bool showGrammarTags;

  /// When false (e.g. native language in overview/drawer), audio and grammar buttons are hidden.
  final bool showAudio;
  final bool centeredLayout;
  final TextEditingController? translationController;
  final bool isEditing;
  final VoidCallback? onTranslationChanged;
  final void Function(String audioUrl)? onAudioUrlUpdated;
  final List<GrammarBreakdownItem>? initialExpandedGrammarItems;
  final ValueChanged<List<GrammarBreakdownItem>?>? onGrammarExpandedItemsChanged;

  const LanguageLemmaWidget({
    super.key,
    required this.card,
    required this.languageCode,
    this.showDescription = true,
    this.showExtraInfo = true,
    this.mutedTitle = false,
    this.showGrammarTags = true,
    this.showAudio = true,
    this.centeredLayout = false,
    this.translationController,
    this.isEditing = false,
    this.onTranslationChanged,
    this.onAudioUrlUpdated,
    this.initialExpandedGrammarItems,
    this.onGrammarExpandedItemsChanged,
  });

  @override
  State<LanguageLemmaWidget> createState() => LanguageLemmaWidgetState();
}

/// State exposed so parents (e.g. [SlidableLemmaWidget]) can call [expandGrammarWith] when opening from a slide action.
class LanguageLemmaWidgetState extends State<LanguageLemmaWidget>
    with SingleTickerProviderStateMixin {
  Offset? _longPressGlobalPosition;
  bool _grammarExpanded = false;
  List<GrammarBreakdownItem>? _grammarItems;
  late final AnimationController _grammarAnimation;

  @override
  void initState() {
    super.initState();
    _grammarAnimation = AnimationController(
      duration: const Duration(milliseconds: 220),
      vsync: this,
    );
    final initialItems = widget.initialExpandedGrammarItems;
    if (initialItems != null && initialItems.isNotEmpty) {
      _grammarItems = initialItems;
      _grammarExpanded = true;
      _grammarAnimation.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant LanguageLemmaWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(
      oldWidget.initialExpandedGrammarItems,
      widget.initialExpandedGrammarItems,
    )) {
      final initialItems = widget.initialExpandedGrammarItems;
      if (initialItems == null || initialItems.isEmpty) {
        if (_grammarExpanded || _grammarItems != null) {
          setState(() {
            _grammarExpanded = false;
            _grammarItems = null;
          });
          _grammarAnimation.reverse();
        }
      } else {
        setState(() {
          _grammarExpanded = true;
          _grammarItems = initialItems;
        });
        _grammarAnimation.forward();
      }
    }
  }

  @override
  void dispose() {
    _grammarAnimation.dispose();
    super.dispose();
  }

  void expandGrammarWith(List<GrammarBreakdownItem> items) {
    setState(() {
      _grammarItems = items;
      _grammarExpanded = true;
    });
    _grammarAnimation.forward();
    widget.onGrammarExpandedItemsChanged?.call(items);
  }

  void _onGrammarToggle(GrammarBreakdownResult? result) {
    if (result == null) {
      setState(() {
        _grammarExpanded = false;
        _grammarItems = null;
      });
      _grammarAnimation.reverse();
      widget.onGrammarExpandedItemsChanged?.call(null);
    } else {
      expandGrammarWith(result.breakdown);
    }
  }

  void _showCopiedBadgeAt(BuildContext context, Offset globalPosition) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Positioned(
          left: globalPosition.dx - 48,
          top: globalPosition.dy - 40,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.inverseSurface,
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                AppLocalizations.of(context)!.commonCopiedToClipboard,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onInverseSurface,
                  fontSize: 11,
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(entry);
    Future.delayed(const Duration(milliseconds: 800), () {
      entry.remove();
    });
  }

  TextStyle _getTitleTextStyle(BuildContext context) {
    // Phrase always uses same size (titleLarge scaled) regardless of IPA/description visibility
    final titleLarge = Theme.of(context).textTheme.titleLarge;
    final baseStyle = titleLarge?.copyWith(
      fontSize: AppTypography.scaleFontSize((titleLarge.fontSize ?? 22) * 0.85),
    );
    return baseStyle?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface,
        ) ??
        TextStyle(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface,
        );
  }

  TextStyle? _getPlaceholderTitleStyle(BuildContext context) {
    return Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w400,
          fontStyle: FontStyle.italic,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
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

  @override
  Widget build(BuildContext context) {
    final isPlaceholder = widget.card.id == 0;
    final titleText = isPlaceholder
        ? 'Lemma to be retrieved'
        : HtmlEntityDecoder.decode(widget.card.translation);
    final titleStyle = isPlaceholder
        ? _getPlaceholderTitleStyle(context)
        : _getTitleTextStyle(context);
    final displayTitleStyle = (!isPlaceholder && widget.mutedTitle)
        ? titleStyle?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.56),
            fontWeight: FontWeight.w600,
          )
        : titleStyle;
    final isCenteredLayout = widget.centeredLayout && !widget.isEditing;
    final showGrammarTags = !widget.isEditing &&
        widget.showGrammarTags &&
        widget.card.id != 0 &&
        widget.card.grammarTags.isNotEmpty;

    final lemmaColumn = Column(
      crossAxisAlignment:
          isCenteredLayout ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        widget.isEditing && widget.translationController != null
            ? TextField(
                controller: widget.translationController,
                onChanged: (_) => widget.onTranslationChanged?.call(),
                style: _getTitleTextStyle(context),
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  isDense: true,
                ),
              )
            : GestureDetector(
                onLongPressDown: (details) {
                  _longPressGlobalPosition = details.globalPosition;
                },
                onLongPress: () {
                  final position = _longPressGlobalPosition;
                  Clipboard.setData(ClipboardData(text: titleText));
                  if (position != null && context.mounted) {
                    _showCopiedBadgeAt(context, position);
                  }
                },
                child: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6.0),
                          child: LanguageFlagWidget(
                            languageCode: widget.languageCode,
                            size: 18,
                          ),
                        ),
                      ),
                      TextSpan(
                        text: widget.languageCode.toLowerCase() == 'ev' &&
                                !isPlaceholder
                            ? transcribeToTengwar(titleText)
                            : titleText,
                        style: displayTitleStyle?.copyWith(
                          fontFamily: widget.languageCode.toLowerCase() == 'ev' &&
                                  !isPlaceholder
                              ? 'TengwarAnnatar'
                              : null,
                        ),
                      ),
                      if (widget.card.id != 0 && widget.showAudio) ...[
                        const TextSpan(text: ' '),
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: LemmaAudioPlayer(
                            lemmaId: widget.card.id,
                            audioPath: widget.card.audioPath,
                            term: widget.card.translation,
                            description: widget.card.description,
                            languageCode: widget.card.languageCode,
                            onAudioUrlUpdated: widget.onAudioUrlUpdated,
                            iconSize: 16.0,
                            showLoadingIndicator: true,
                            alwaysShowVolumeIcon: true,
                          ),
                        ),
                      ],
                    ],
                  ),
                  textAlign: isCenteredLayout ? TextAlign.center : TextAlign.start,
                ),
              ),
        if (!widget.isEditing &&
            widget.showExtraInfo &&
            widget.card.ipa != null &&
            widget.card.ipa!.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            '/${widget.card.ipa}/',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: AppTypography.scaleFontSize(13),
                  color: Theme.of(context).colorScheme.onSurface.withValues(
                        alpha: 0.7,
                      ),
                ),
            softWrap: true,
            overflow: TextOverflow.visible,
            textAlign: isCenteredLayout ? TextAlign.center : TextAlign.start,
          ),
        ],
        if ((widget.card.description != null &&
                widget.card.description!.isNotEmpty &&
                widget.showDescription) ||
            (widget.card.id != 0 && widget.showAudio)) ...[
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                if (widget.card.description != null &&
                    widget.card.description!.isNotEmpty &&
                    widget.showDescription &&
                    !widget.isEditing)
                  TextSpan(
                    text: widget.languageCode.toLowerCase() == 'ev'
                        ? transcribeToTengwar(widget.card.description!)
                        : HtmlEntityDecoder.decode(widget.card.description!),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.8),
                          height: 1.4,
                          fontFamily: widget.languageCode.toLowerCase() == 'ev'
                              ? 'TengwarAnnatar'
                              : null,
                        ),
                  ),
                if (widget.card.id != 0 && widget.showAudio)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 4.0),
                      child: GrammarBreakdownButton(
                        lemmaId: widget.card.id,
                        iconSize: 16.0,
                        isExpanded: _grammarExpanded,
                        onToggleExpand: _onGrammarToggle,
                      ),
                    ),
                  ),
              ],
            ),
            textAlign: isCenteredLayout ? TextAlign.center : TextAlign.start,
          ),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _grammarItems == null
              ? const SizedBox.shrink()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: isCenteredLayout
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    AnimatedBuilder(
                      animation: _grammarAnimation,
                      builder: (context, child) => ClipRect(
                        child: Align(
                          alignment: Alignment.topCenter,
                          heightFactor: _grammarAnimation.value,
                          child: child,
                        ),
                      ),
                      child: FadeTransition(
                        opacity: _grammarAnimation,
                        child: _buildGrammarBullets(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment:
          isCenteredLayout ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        lemmaColumn,
        if (showGrammarTags) ...[
          const SizedBox(height: 8),
          _buildGrammarTags(context, centered: isCenteredLayout),
        ],
      ],
    );
  }

  Widget _buildGrammarTags(
    BuildContext context, {
    required bool centered,
  }) {
    final sortedTags = [...widget.card.grammarTags]
      ..sort((a, b) {
        if (a.isPrimary != b.isPrimary) {
          return a.isPrimary ? -1 : 1;
        }
        return b.confidenceScore.compareTo(a.confidenceScore);
      });
    return _FadingLanguageTagsRow(
      sortedTags: sortedTags,
      learningLanguageCode: widget.languageCode,
      badgeOpacityFromConfidence: _badgeOpacityFromConfidence,
      badgeTitleWithEllipsis: _badgeTitleWithEllipsis,
    );
  }

  Widget _buildGrammarBullets(BuildContext context) {
    final theme = Theme.of(context);
    final items = _grammarItems!;
    return Padding(
      padding: const EdgeInsets.only(top: 4, right: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: items.map((item) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    '•',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.wordGroup,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.explanation,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.8),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _FadingLanguageTagsRow extends StatefulWidget {
  final List<DictionaryCardGrammarTag> sortedTags;
  final String learningLanguageCode;
  final double Function(double confidenceScore) badgeOpacityFromConfidence;
  final String Function(String title) badgeTitleWithEllipsis;

  const _FadingLanguageTagsRow({
    required this.sortedTags,
    required this.learningLanguageCode,
    required this.badgeOpacityFromConfidence,
    required this.badgeTitleWithEllipsis,
  });

  @override
  State<_FadingLanguageTagsRow> createState() => _FadingLanguageTagsRowState();
}

class _FadingLanguageTagsRowState extends State<_FadingLanguageTagsRow> {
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
                final nativeCode =
                    context.read<AuthProvider>().currentUser?.langNative;
                final canOpen = nativeCode != null && nativeCode.trim().isNotEmpty;
                final bg = Theme.of(context).colorScheme.onSurface.withValues(
                      alpha: widget.badgeOpacityFromConfidence(tag.confidenceScore),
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
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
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
