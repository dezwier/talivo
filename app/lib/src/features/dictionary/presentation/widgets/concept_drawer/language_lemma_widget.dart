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
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item_fading_tags_row.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:provider/provider.dart';

class MissingLemmaRow extends StatelessWidget {
  static const String placeholderText = 'Lemma to be retrieved';

  final String languageCode;
  final bool centeredLayout;
  final bool showGenerateButton;
  final bool isGenerating;
  final VoidCallback? onGeneratePressed;

  const MissingLemmaRow({
    super.key,
    required this.languageCode,
    this.centeredLayout = false,
    this.showGenerateButton = false,
    this.isGenerating = false,
    this.onGeneratePressed,
  });

  TextStyle? _placeholderStyle(BuildContext context) {
    return Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w400,
          fontStyle: FontStyle.italic,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
  }

  @override
  Widget build(BuildContext context) {
    final showButton = showGenerateButton && onGeneratePressed != null;
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: LanguageFlagWidget(
            languageCode: languageCode,
            size: 18,
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            placeholderText,
            style: _placeholderStyle(context),
            textAlign: centeredLayout ? TextAlign.center : TextAlign.start,
          ),
        ),
        if (showButton) ...[
          const SizedBox(width: 6),
          SizedBox(
            width: 28,
            height: 28,
            child: IgnorePointer(
              ignoring: isGenerating,
              child: IconButton(
                onPressed: onGeneratePressed,
                style: IconButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(28, 28),
                ),
                icon: isGenerating
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Theme.of(context).colorScheme.primary,
                          backgroundColor: Colors.transparent,
                        ),
                      )
                    : Icon(
                        Icons.auto_awesome,
                        size: 15,
                      ),
              ),
            ),
          ),
        ],
      ],
    );
    if (centeredLayout) {
      return Align(
        alignment: Alignment.center,
        child: row,
      );
    }
    return row;
  }
}

class LanguageLemmaWidget extends StatefulWidget {
  final DictionaryCard card;
  final String languageCode;

  /// When set and equals [languageCode], [enabledLearningScriptCodes] filters [card.scriptTexts].
  final String? targetLanguageCodeForScriptFilter;

  /// Non-null: only these script codes are shown for the learning language (see Cards filter).
  final List<String>? enabledLearningScriptCodes;
  final bool showDescription;
  final bool showExtraInfo;
  final bool showGender;
  final bool showArticle;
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
  final ValueChanged<List<GrammarBreakdownItem>?>?
      onGrammarExpandedItemsChanged;

  /// Passed to [LemmaAudioPlayer] when [showAudio] is true.
  final bool lemmaAudioAutoPlay;
  final String? titlePrimaryOverride;
  final Color? titlePrimaryColor;
  final String? titleSecondaryOverride;
  final Color? titleSecondaryColor;
  final bool forceSecondaryOnNewLine;
  final bool forceSecondaryInline;
  final bool suppressCardScriptTexts;
  final String? topLineOverride;
  final Color? topLineColor;

  const LanguageLemmaWidget({
    super.key,
    required this.card,
    required this.languageCode,
    this.targetLanguageCodeForScriptFilter,
    this.enabledLearningScriptCodes,
    this.showDescription = true,
    this.showExtraInfo = true,
    this.showGender = true,
    this.showArticle = true,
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
    this.lemmaAudioAutoPlay = false,
    this.titlePrimaryOverride,
    this.titlePrimaryColor,
    this.titleSecondaryOverride,
    this.titleSecondaryColor,
    this.forceSecondaryOnNewLine = false,
    this.forceSecondaryInline = false,
    this.suppressCardScriptTexts = false,
    this.topLineOverride,
    this.topLineColor,
  });

  @override
  State<LanguageLemmaWidget> createState() => LanguageLemmaWidgetState();
}

/// State exposed so parents can call [expandGrammarWith] when opening expanded grammar from outside.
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
    if (widget.card.entryKind != 'word' &&
        initialItems != null &&
        initialItems.isNotEmpty) {
      _grammarItems = initialItems;
      _grammarExpanded = true;
      _grammarAnimation.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant LanguageLemmaWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.card.entryKind == 'word' &&
        (_grammarExpanded || _grammarItems != null)) {
      setState(() {
        _grammarExpanded = false;
        _grammarItems = null;
      });
      _grammarAnimation.reverse();
      widget.onGrammarExpandedItemsChanged?.call(null);
    }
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
      } else if (widget.card.entryKind != 'word') {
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
    if (widget.card.entryKind == 'word') return;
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

  String _toSentenceCase(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return trimmed;
    final chars = trimmed.split('');
    for (var index = 0; index < chars.length; index++) {
      final char = chars[index];
      final upper = char.toUpperCase();
      final lower = char.toLowerCase();
      final isCasedLetter = upper != lower;
      if (!isCasedLetter) {
        continue;
      }
      if (char != upper) {
        chars[index] = upper;
        return chars.join();
      }
      return trimmed;
    }
    return trimmed;
  }

  String? _shortGenderAbbreviation(String? genderRaw) {
    final gender = genderRaw?.trim().toLowerCase();
    if (gender == null || gender.isEmpty) return null;
    switch (gender) {
      case 'masculine':
        return 'm.';
      case 'feminine':
        return 'f.';
      case 'neuter':
        return 'n.';
      case 'common':
        return 'c.';
      case 'uter':
        return 'u.';
      case 'animate':
        return 'anim.';
      case 'inanimate':
        return 'inan.';
      case 'personal':
        return 'pers.';
      case 'impersonal':
        return 'impers.';
      case 'virile':
        return 'vir.';
      case 'nonvirile':
        return 'nonvir.';
      case 'human':
        return 'hum.';
      case 'nonhuman':
        return 'nonhum.';
      case 'other':
        return 'oth.';
      default:
        return null;
    }
  }

  String? _buildWordMetadataLine(
    DictionaryCardLemmaWord? lemmaWord, {
    required bool showGender,
    required bool showArticle,
  }) {
    if (lemmaWord == null) return null;
    final metaSegments = <String>[];
    if (showGender) {
      final genderAbbrev = _shortGenderAbbreviation(lemmaWord.gender);
      if (genderAbbrev != null) {
        metaSegments.add(genderAbbrev);
      }
    }
    if (showArticle) {
      final article = lemmaWord.article?.trim();
      if (article != null && article.isNotEmpty) {
        metaSegments.add(article);
      }
    }
    final pos = lemmaWord.pos?.trim();
    if (pos != null && pos.isNotEmpty) {
      metaSegments.add(pos);
    }
    if (metaSegments.isEmpty) return null;
    return metaSegments.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final isAdminUser = context.select<AuthProvider?, bool>(
      (auth) => auth?.currentUser?.isAdmin ?? false,
    );
    final isPlaceholder = widget.card.id == 0;
    final titleText = isPlaceholder
        ? MissingLemmaRow.placeholderText
        : HtmlEntityDecoder.decode(widget.card.translation);
    final tFilter =
        widget.targetLanguageCodeForScriptFilter?.trim().toLowerCase();
    final langNorm = widget.languageCode.trim().toLowerCase();
    final applyScriptFilter = tFilter != null &&
        tFilter.isNotEmpty &&
        langNorm == tFilter &&
        widget.enabledLearningScriptCodes != null;
    var scriptTexts = widget.suppressCardScriptTexts
        ? <DictionaryCardScriptText>[]
        : widget.card.scriptTexts
            .where((row) => row.text.trim().isNotEmpty)
            .toList()
      ..sort((a, b) {
        if (a.isDefault != b.isDefault) {
          return a.isDefault ? -1 : 1;
        }
        return a.learningOrder.compareTo(b.learningOrder);
      });
    if (applyScriptFilter) {
      final allow = widget.enabledLearningScriptCodes!
          .map((c) => c.trim().toLowerCase())
          .where((c) => c.isNotEmpty)
          .toSet();
      scriptTexts =
          scriptTexts.where((row) => allow.contains(row.scriptCode)).toList();
    }
    final primaryScriptText = widget.titlePrimaryOverride ??
        (scriptTexts.isNotEmpty
            ? HtmlEntityDecoder.decode(scriptTexts.first.text.trim())
            : titleText);
    final secondaryScriptTexts = widget.titleSecondaryOverride != null
        ? <String>[widget.titleSecondaryOverride!]
        : scriptTexts
            .skip(1)
            .map((row) => HtmlEntityDecoder.decode(row.text.trim()))
            .where((text) => text.isNotEmpty && text != primaryScriptText)
            .toList();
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
    final isWordLemma = !isPlaceholder && widget.card.entryKind == 'word';
    final isPhraseOrSentence = !isPlaceholder &&
        (widget.card.entryKind == 'phrase' ||
            widget.card.entryKind == 'sentence');
    final showGrammarBreakdown = widget.showAudio && !isWordLemma;
    final wordMetadataLine = isWordLemma
        ? _buildWordMetadataLine(
            widget.card.lemmaWord,
            showGender: widget.showGender,
            showArticle: widget.showArticle,
          )
        : null;
    final displayPrimaryText =
        (isPlaceholder || widget.titlePrimaryOverride != null)
            ? primaryScriptText
            : _toSentenceCase(primaryScriptText);
    final displaySecondaryScriptTexts = isPlaceholder
        ? secondaryScriptTexts
        : widget.titleSecondaryOverride != null
            ? secondaryScriptTexts
            : secondaryScriptTexts.map(_toSentenceCase).toList(growable: false);
    final topLineText = widget.topLineOverride?.trim();
    final hasTopLine = topLineText != null && topLineText.isNotEmpty;
    final rawExamplePhrase =
        isWordLemma ? widget.card.lemmaWord?.exampleSentence : null;
    final hasExamplePhrase = rawExamplePhrase != null &&
        rawExamplePhrase.trim().isNotEmpty &&
        widget.showDescription &&
        !widget.isEditing;
    final examplePhrase = hasExamplePhrase ? rawExamplePhrase : '';

    final lemmaColumn = Column(
      crossAxisAlignment: isCenteredLayout
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        if (hasTopLine && !widget.isEditing) ...[
          Text(
            topLineText,
            textAlign: isCenteredLayout ? TextAlign.center : TextAlign.start,
            style: _getTitleTextStyle(context).copyWith(
              color: widget.topLineColor ??
                  Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
        ],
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
                  final clipboardText = displaySecondaryScriptTexts.isNotEmpty
                      ? '$displayPrimaryText | ${displaySecondaryScriptTexts.join(' | ')}'
                      : displayPrimaryText;
                  Clipboard.setData(ClipboardData(text: clipboardText));
                  if (position != null && context.mounted) {
                    _showCopiedBadgeAt(context, position);
                  }
                },
                child: isPlaceholder
                    ? MissingLemmaRow(
                        languageCode: widget.languageCode,
                        centeredLayout: isCenteredLayout,
                      )
                    : Text.rich(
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
                                  ? transcribeToTengwar(displayPrimaryText)
                                  : displayPrimaryText,
                              style: displayTitleStyle?.copyWith(
                                color: widget.titlePrimaryColor,
                                fontFamily:
                                    widget.languageCode.toLowerCase() == 'ev' &&
                                            !isPlaceholder
                                        ? 'TengwarAnnatar'
                                        : null,
                              ),
                            ),
                            if (!isPlaceholder &&
                                displaySecondaryScriptTexts.isNotEmpty)
                              for (int i = 0;
                                  i < displaySecondaryScriptTexts.length;
                                  i++) ...[
                                if (!isPhraseOrSentence ||
                                    widget.forceSecondaryInline)
                                  if (!widget.forceSecondaryOnNewLine)
                                    TextSpan(
                                      text: '  ·  ',
                                      style: displayTitleStyle?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.36),
                                      ),
                                    ),
                                if ((isPhraseOrSentence &&
                                        !widget.forceSecondaryInline) ||
                                    widget.forceSecondaryOnNewLine)
                                  const TextSpan(text: '\n'),
                                TextSpan(
                                  text: displaySecondaryScriptTexts[i],
                                  style: displayTitleStyle?.copyWith(
                                    color: widget.titleSecondaryColor ??
                                        Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(
                                              alpha: (0.58 - (i * 0.10))
                                                  .clamp(0.28, 0.58),
                                            ),
                                  ),
                                ),
                              ],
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
                                  enableForceRefreshOnLongPress: isAdminUser,
                                  autoPlay: widget.lemmaAudioAutoPlay,
                                ),
                              ),
                            ],
                          ],
                        ),
                        textAlign: isCenteredLayout
                            ? TextAlign.center
                            : TextAlign.start,
                      ),
              ),
        if (!widget.isEditing &&
            widget.showExtraInfo &&
            ((widget.card.ipa != null && widget.card.ipa!.isNotEmpty) ||
                (wordMetadataLine != null && wordMetadataLine.isNotEmpty))) ...[
          const SizedBox(height: 1),
          Text(
            [
              if (widget.card.ipa != null && widget.card.ipa!.isNotEmpty)
                '/${widget.card.ipa}/',
              if (wordMetadataLine != null && wordMetadataLine.isNotEmpty)
                wordMetadataLine,
            ].join(' · '),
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
            (widget.card.id != 0 && showGrammarBreakdown)) ...[
          const SizedBox(height: 6),
          SizedBox(
            width: isCenteredLayout ? double.infinity : null,
            child: Text.rich(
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
                            fontFamily:
                                widget.languageCode.toLowerCase() == 'ev'
                                    ? 'TengwarAnnatar'
                                    : null,
                          ),
                    ),
                  if (widget.card.id != 0 && showGrammarBreakdown)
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
          ),
        ],
        if (hasExamplePhrase) ...[
          const SizedBox(height: 6),
          SizedBox(
            width: isCenteredLayout ? double.infinity : null,
            child: Text(
              widget.languageCode.toLowerCase() == 'ev'
                  ? transcribeToTengwar(examplePhrase)
                  : HtmlEntityDecoder.decode(examplePhrase),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.78),
                    fontStyle: FontStyle.italic,
                    height: 1.4,
                    fontFamily: widget.languageCode.toLowerCase() == 'ev'
                        ? 'TengwarAnnatar'
                        : null,
                  ),
              textAlign: isCenteredLayout ? TextAlign.center : TextAlign.start,
            ),
          ),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: isWordLemma || _grammarItems == null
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
      crossAxisAlignment: isCenteredLayout
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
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
    final sortedTags = grammarTagsSortedForDisplay(widget.card.grammarTags);
    return DictionaryItemFadingTagsRow(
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
