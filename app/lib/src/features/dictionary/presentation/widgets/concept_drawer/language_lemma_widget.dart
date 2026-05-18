import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/utils/ipa_utils.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_admin_long_press_shell.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_bullets_column.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_grammar_tags.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_text_helpers.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/missing_lemma_row.dart';
import 'package:provider/provider.dart';

// Re-export sibling widgets and helpers so existing call sites that import this
// hub keep resolving symbols without having to chase the new files.
export 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_overlay_header.dart';
export 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/missing_lemma_row.dart';
export 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_grammar_tags.dart';
export 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_text_helpers.dart';

part 'language_lemma_widget_title.dart';

class LanguageLemmaWidget extends StatefulWidget {
  final DictionaryCard card;
  final String languageCode;

  /// When set and equals [languageCode], [enabledLearningScriptCodes] filters [card.scriptTexts].
  final String? targetLanguageCodeForScriptFilter;

  /// Overrides native language for “shared single script” sizing (see [learningFontSizingContextFromSessionCodes]).
  /// When null, uses [AuthProvider.currentUser.langNative].
  final String? nativeLanguageCodeForScriptSizing;

  /// Non-null: only these script codes are shown for the learning language (see Cards filter).
  final List<String>? enabledLearningScriptCodes;

  /// When true, only the default script row is shown (no romanization / secondary lines).
  final bool showOnlyDefaultScript;
  final bool showDescription;
  final bool showExampleSentence;
  final bool showExtraInfo;
  final bool showGender;
  final bool showArticle;
  final bool mutedTitle;
  final bool showGrammarTags;

  /// When false (e.g. native language in overview/drawer), audio and grammar buttons are hidden.
  final bool showAudio;

  /// When true with [showAudio], [LemmaAudioPlayer] sits inline after the title phrase (same line).
  final bool inlineLemmaAudioAfterTitle;

  /// Inline grammar-breakdown icon/button (phrase/sentence). Independent of [showAudio].
  /// When false, IPA is hidden but word metadata (gender, article, POS) may still show if [showExtraInfo].
  final bool showIpa;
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
  final WidgetBuilder? customTitleBuilder;
  final bool showTitle;
  final bool showTitleMetadataRow;
  final double descriptionTopSpacing;
  final double wordTitleScale;

  const LanguageLemmaWidget({
    super.key,
    required this.card,
    required this.languageCode,
    this.targetLanguageCodeForScriptFilter,
    this.nativeLanguageCodeForScriptSizing,
    this.enabledLearningScriptCodes,
    this.showOnlyDefaultScript = false,
    this.showDescription = true,
    this.showExampleSentence = true,
    this.showExtraInfo = true,
    this.showGender = true,
    this.showArticle = true,
    this.mutedTitle = false,
    this.showGrammarTags = true,
    this.showAudio = true,
    this.inlineLemmaAudioAfterTitle = false,
    this.showIpa = true,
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
    this.customTitleBuilder,
    this.showTitle = true,
    this.showTitleMetadataRow = true,
    this.descriptionTopSpacing = 18,
    this.wordTitleScale = 1.28,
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

  @override
  Widget build(BuildContext context) {
    final isAdminUser = context.select<AuthProvider?, bool>(
      (auth) => auth?.currentUser?.isAdmin ?? false,
    );
    final isPlaceholder = widget.card.id == 0;
    final titleText = isPlaceholder
        ? AppLocalizations.of(context)!.dictionaryCardContentPending
        : HtmlEntityDecoder.decode(widget.card.translation);
    final tFilter =
        widget.targetLanguageCodeForScriptFilter?.trim().toLowerCase();
    final langNorm = widget.languageCode.trim().toLowerCase();
    final applyScriptFilter = tFilter != null &&
        tFilter.isNotEmpty &&
        langNorm == tFilter &&
        widget.enabledLearningScriptCodes != null;
    var scriptTextsMeta = widget.card.scriptTexts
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
      scriptTextsMeta = scriptTextsMeta
          .where((row) => allow.contains(row.scriptCode.trim().toLowerCase()))
          .toList();
    }
    if (widget.showOnlyDefaultScript && scriptTextsMeta.length > 1) {
      scriptTextsMeta = scriptTextsMeta.take(1).toList();
    }
    final scriptTexts = widget.suppressCardScriptTexts
        ? <DictionaryCardScriptText>[]
        : List<DictionaryCardScriptText>.from(scriptTextsMeta);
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
        ? getPlaceholderTitleStyle(context)
        : getTitleTextStyle(context);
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
    final entryKindNorm = widget.card.entryKind?.trim().toLowerCase();
    final isWordLemma = !isPlaceholder && entryKindNorm == 'word';
    final isPhraseOrSentence = !isPlaceholder &&
        (entryKindNorm == 'phrase' || entryKindNorm == 'sentence');
    final effectiveForceSecondaryInline =
        isWordLemma ? true : widget.forceSecondaryInline;
    final effectiveForceSecondaryOnNewLine =
        isWordLemma ? false : widget.forceSecondaryOnNewLine;
    final wordMetadataLine = isWordLemma
        ? dictionaryCardWordMetadataLine(
            widget.card.lemmaWord,
            showGender: widget.showGender,
            showArticle: widget.showArticle,
          )
        : null;
    final hasIpaString =
        widget.showIpa && normalizeIpa(widget.card.ipa).isNotEmpty;
    final hasWordMetadata =
        wordMetadataLine != null && wordMetadataLine.isNotEmpty;
    final showIpaMetadataRow = !widget.isEditing &&
        widget.showExtraInfo &&
        (hasIpaString || hasWordMetadata);
    final showLemmaAudio = widget.card.id != 0 && widget.showAudio;
    final inlineLemmaAudio = widget.inlineLemmaAudioAfterTitle &&
        showLemmaAudio &&
        !isPlaceholder &&
        !widget.isEditing;
    final baseTitleStyle = getTitleTextStyle(context);
    final syncedAudioIconSize =
        ((displayTitleStyle ?? baseTitleStyle).fontSize ?? 22)
            .clamp(16.0, 34.0);
    final displayPrimaryText =
        (isPlaceholder || widget.titlePrimaryOverride != null)
            ? primaryScriptText
            : toSentenceCase(primaryScriptText);
    final displaySecondaryScriptTexts = isPlaceholder
        ? secondaryScriptTexts
        : widget.titleSecondaryOverride != null
            ? secondaryScriptTexts
            : secondaryScriptTexts.map(toSentenceCase).toList(growable: false);
    final normalizedPrimaryText = isWordLemma
        ? singleLineWordText(displayPrimaryText)
        : displayPrimaryText;
    final normalizedSecondaryTexts = isWordLemma
        ? displaySecondaryScriptTexts
            .map(singleLineWordText)
            .where((t) => t.isNotEmpty)
            .toList(growable: false)
        : displaySecondaryScriptTexts;
    final learnFilterNorm =
        widget.targetLanguageCodeForScriptFilter?.trim().toLowerCase();
    final isLearningLanguageLemma = learnFilterNorm != null &&
        learnFilterNorm.isNotEmpty &&
        learnFilterNorm == langNorm;
    final useFullCardScriptRowsForTitle = !isPlaceholder &&
        widget.titlePrimaryOverride == null &&
        widget.titleSecondaryOverride == null &&
        isLearningLanguageLemma;
    final applyLearningDbFontSizingToTitle =
        !isPlaceholder && isLearningLanguageLemma && isWordLemma;
    final learningFontSizingContext = this.learningFontSizingContext(
      context,
      enableForLearningLemma: applyLearningDbFontSizingToTitle,
    );
    final topLineText = widget.topLineOverride?.trim();
    final hasTopLine = topLineText != null && topLineText.isNotEmpty;
    final rawExamplePhrase =
        isWordLemma ? widget.card.lemmaWord?.exampleSentence : null;
    final hasExamplePhrase = rawExamplePhrase != null &&
        rawExamplePhrase.trim().isNotEmpty &&
        widget.showDescription &&
        widget.showExampleSentence &&
        !widget.isEditing;
    final examplePhrase = hasExamplePhrase ? rawExamplePhrase : '';
    final topLineScriptMetaRow =
        scriptTextsMeta.isNotEmpty ? scriptTextsMeta.first : null;
    final topLineScriptName = topLineScriptMetaRow == null
        ? null
        : () {
            final n = topLineScriptMetaRow.scriptName.trim();
            return n.isEmpty ? null : n;
          }();
    final topLineScriptCode = topLineScriptMetaRow == null
        ? null
        : () {
            final c = topLineScriptMetaRow.scriptCode.trim();
            return c.isEmpty ? null : c;
          }();
    final topLineLearningFontSize = topLineScriptMetaRow?.learningFontSize;

    final lemmaColumn = Column(
      crossAxisAlignment: isCenteredLayout
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        if (hasTopLine && !widget.isEditing) ...[
          applyLearningDbFontSizingToTitle
              ? Text.rich(
                  TextSpan(
                    children: [
                      for (final span in textSpansForSingleScriptPhrase(
                        langNorm == 'ev'
                            ? transcribeToTengwar(topLineText)
                            : topLineText,
                        getTitleTextStyle(context),
                        scriptName: topLineScriptName,
                        scriptCode: topLineScriptCode,
                        learningFontSizeFromApi: topLineLearningFontSize,
                        useTengwarFont: langNorm == 'ev',
                        applyDbScriptSizing: applyLearningDbFontSizingToTitle,
                        learningFontSizingContext: learningFontSizingContext,
                      ))
                        TextSpan(
                          text: span.text,
                          style: span.style?.copyWith(
                                color: widget.topLineColor ??
                                    Theme.of(context).colorScheme.onSurface,
                              ) ??
                              TextStyle(
                                color: widget.topLineColor ??
                                    Theme.of(context).colorScheme.onSurface,
                              ),
                        ),
                    ],
                  ),
                  textAlign:
                      isCenteredLayout ? TextAlign.center : TextAlign.start,
                  textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                )
              : Text(
                  topLineText,
                  textAlign:
                      isCenteredLayout ? TextAlign.center : TextAlign.start,
                  style: getTitleTextStyle(context).copyWith(
                    color: widget.topLineColor ??
                        Theme.of(context).colorScheme.onSurface,
                  ),
                ),
          const SizedBox(height: 2),
        ],
        widget.showTitle &&
                widget.isEditing &&
                widget.translationController != null
            ? TextField(
                controller: widget.translationController,
                onChanged: (_) => widget.onTranslationChanged?.call(),
                style: getTitleTextStyle(context),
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
            : widget.showTitle && widget.customTitleBuilder != null
                ? widget.customTitleBuilder!(context)
                : widget.showTitle
                    ? GestureDetector(
                        onLongPressDown: (details) {
                          _longPressGlobalPosition = details.globalPosition;
                        },
                        onLongPress: () {
                          final position = _longPressGlobalPosition;
                          final clipboardText = displaySecondaryScriptTexts
                                  .isNotEmpty
                              ? '$displayPrimaryText | ${displaySecondaryScriptTexts.join(' | ')}'
                              : displayPrimaryText;
                          Clipboard.setData(ClipboardData(text: clipboardText));
                          if (position != null && context.mounted) {
                            showCopiedBadgeAt(context, position);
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
                                    ...buildLemmaTitleRichChildren(
                                      context,
                                      isPlaceholder: isPlaceholder,
                                      displayTitleStyle: displayTitleStyle,
                                      applyLearningDbFontSizingToTitle:
                                          applyLearningDbFontSizingToTitle,
                                      useFullCardScriptRowsForTitle:
                                          useFullCardScriptRowsForTitle,
                                      learningFontSizingContext:
                                          learningFontSizingContext,
                                      displayScriptTexts: scriptTexts,
                                      metaScriptTexts: scriptTextsMeta,
                                      displayPrimaryText: normalizedPrimaryText,
                                      displaySecondaryScriptTexts:
                                          normalizedSecondaryTexts,
                                      isPhraseOrSentence: isPhraseOrSentence,
                                      forceSecondaryInline:
                                          effectiveForceSecondaryInline,
                                      forceSecondaryOnNewLine:
                                          effectiveForceSecondaryOnNewLine,
                                      titlePrimaryColor:
                                          widget.titlePrimaryColor,
                                      titleSecondaryColor:
                                          widget.titleSecondaryColor,
                                    ),
                                    if (inlineLemmaAudio) ...[
                                      const WidgetSpan(
                                        alignment: PlaceholderAlignment.middle,
                                        child: SizedBox(width: 6),
                                      ),
                                      WidgetSpan(
                                        alignment: PlaceholderAlignment.middle,
                                        child: SizedBox(
                                          width: syncedAudioIconSize,
                                          height: syncedAudioIconSize,
                                          child: Center(
                                            child: Transform.translate(
                                              offset: const Offset(0, -2),
                                              child: LemmaAudioPlayer(
                                                lemmaId: widget.card.id,
                                                audioPath:
                                                    widget.card.audioPath,
                                                term: widget.card.translation,
                                                description:
                                                    widget.card.description,
                                                languageCode:
                                                    widget.card.languageCode,
                                                onAudioUrlUpdated:
                                                    widget.onAudioUrlUpdated,
                                                iconSize: syncedAudioIconSize,
                                                alwaysShowVolumeIcon: true,
                                                enableForceRefreshOnLongPress:
                                                    isAdminUser,
                                                autoPlay:
                                                    widget.lemmaAudioAutoPlay,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                textHeightBehavior:
                                    kScriptAwareRichTextHeightBehavior,
                                textAlign: isCenteredLayout
                                    ? TextAlign.center
                                    : TextAlign.start,
                                maxLines: isWordLemma ? 1 : null,
                                softWrap: !isWordLemma,
                                overflow: isWordLemma
                                    ? TextOverflow.ellipsis
                                    : TextOverflow.visible,
                              ),
                      )
                    : const SizedBox.shrink(),
        if ((widget.showTitleMetadataRow && showIpaMetadataRow) ||
            (showLemmaAudio && !inlineLemmaAudio)) ...[
          const SizedBox(height: 1),
          if (widget.showTitleMetadataRow && showIpaMetadataRow)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: [
                      if (hasIpaString) formatIpaForDisplay(widget.card.ipa),
                      if (hasWordMetadata) wordMetadataLine,
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: AppTypography.scaleFontSize(13),
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
                        ),
                  ),
                ],
              ),
              softWrap: true,
              overflow: TextOverflow.visible,
              textAlign: isCenteredLayout ? TextAlign.center : TextAlign.start,
            )
          else
            Align(
              alignment:
                  isCenteredLayout ? Alignment.center : Alignment.centerLeft,
              child: LemmaAudioPlayer(
                lemmaId: widget.card.id,
                audioPath: widget.card.audioPath,
                term: widget.card.translation,
                description: widget.card.description,
                languageCode: widget.card.languageCode,
                onAudioUrlUpdated: widget.onAudioUrlUpdated,
                iconSize: syncedAudioIconSize,
                alwaysShowVolumeIcon: true,
                enableForceRefreshOnLongPress: isAdminUser,
                autoPlay: widget.lemmaAudioAutoPlay,
              ),
            ),
        ],
        if (widget.card.description != null &&
            widget.card.description!.isNotEmpty &&
            widget.showDescription) ...[
          SizedBox(height: widget.descriptionTopSpacing),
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
                        child: Builder(
                          builder: (context) {
                            final user =
                                context.watch<AuthProvider?>()?.currentUser;
                            final bullets = GrammarBreakdownBulletsColumn(
                              items: _grammarItems!,
                            );
                            final expl = user?.langNative.trim() ?? '';
                            if (user?.isAdmin != true || expl.isEmpty) {
                              return bullets;
                            }
                            return GrammarBreakdownAdminLongPressShell(
                              isAdmin: true,
                              lemmaId: widget.card.id,
                              explanationLanguageCode: expl.toLowerCase(),
                              userId: user!.id,
                              onRegenerated: (r) =>
                                  expandGrammarWith(r.breakdown),
                              child: bullets,
                            );
                          },
                        ),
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
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        lemmaColumn,
        if (showGrammarTags) ...[
          const SizedBox(height: 8),
          LanguageLemmaGrammarTags(
            grammarTags: widget.card.grammarTags,
            learningLanguageCode: widget.languageCode,
          ),
        ],
      ],
    );
  }
}

