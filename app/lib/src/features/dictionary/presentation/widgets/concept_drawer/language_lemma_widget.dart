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
import 'package:archipelago/src/common_widgets/grammar_breakdown_admin_long_press_shell.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_button.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item_fading_tags_row.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_bullets_column.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:provider/provider.dart';

String? dictionaryCardWordMetadataLine(
  DictionaryCardLemmaWord? lemmaWord, {
  required bool showGender,
  required bool showArticle,
}) {
  if (lemmaWord == null) return null;
  final metaSegments = <String>[];
  if (showGender) {
    final gender = lemmaWord.gender?.trim().toLowerCase();
    final genderAbbrev = switch (gender) {
      'masculine' => 'm.',
      'feminine' => 'f.',
      'neuter' => 'n.',
      'common' => 'c.',
      'uter' => 'u.',
      'animate' => 'anim.',
      'inanimate' => 'inan.',
      'personal' => 'pers.',
      'impersonal' => 'impers.',
      'virile' => 'vir.',
      'nonvirile' => 'nonvir.',
      'human' => 'hum.',
      'nonhuman' => 'nonhum.',
      'other' => 'oth.',
      _ => null,
    };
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

class LanguageLemmaOverlayHeader extends StatelessWidget {
  final DictionaryCard card;
  final String languageCode;
  final DictionaryCard? secondaryCard;
  final String? secondaryLanguageCode;
  final bool showIpaAndWordInfo;
  final bool showGender;
  final bool showArticle;
  final bool includeFlag;
  final bool centered;
  final bool showAudioButton;
  final bool autoPlayAudio;

  const LanguageLemmaOverlayHeader({
    super.key,
    required this.card,
    required this.languageCode,
    this.secondaryCard,
    this.secondaryLanguageCode,
    this.showIpaAndWordInfo = false,
    this.showGender = true,
    this.showArticle = true,
    this.includeFlag = true,
    this.centered = false,
    this.showAudioButton = false,
    this.autoPlayAudio = false,
  });

  @override
  Widget build(BuildContext context) {
    final langNorm = languageCode.trim().toLowerCase();
    final isWordLemma = card.id != 0 && card.entryKind == 'word';
    final scriptRows = dictionaryCardResolvedScriptTextRows(
      card: card,
      languageCode: languageCode,
      suppressScriptTexts: false,
    );
    final displayTitleLines = <String>[];
    if (scriptRows.isNotEmpty) {
      for (final row in scriptRows) {
        final text = HtmlEntityDecoder.decode(row.text.trim());
        if (text.isEmpty) continue;
        final display = card.id == 0 ? text : dictionaryLemmaSentenceCase(text);
        if (!displayTitleLines.contains(display)) {
          displayTitleLines.add(display);
        }
      }
    }
    if (displayTitleLines.isEmpty) {
      final fallback = dictionaryCardPrimaryTitleText(
        card: card,
        languageCode: languageCode,
      );
      displayTitleLines.add(
        card.id == 0 ? fallback : dictionaryLemmaSentenceCase(fallback),
      );
    }
    final secondaryLangNorm =
        secondaryLanguageCode?.trim().toLowerCase() ?? '';
    final secondaryRawTitle = secondaryCard == null || secondaryLanguageCode == null
        ? null
        : dictionaryCardPrimaryTitleText(
            card: secondaryCard!,
            languageCode: secondaryLanguageCode!,
          );
    final secondaryDisplayTitle = secondaryRawTitle == null
        ? null
        : (secondaryCard!.id == 0
            ? secondaryRawTitle
            : dictionaryLemmaSentenceCase(secondaryRawTitle));
    final baseTitle = Theme.of(context).textTheme.titleLarge;
    final baseSize = AppTypography.scaleFontSize((baseTitle?.fontSize ?? 22) * 0.95);
    final phraseSize = isWordLemma ? baseSize * 1.28 : baseSize * 1.00;
    final overlayFlagSize = phraseSize.clamp(20.0, 36.0);
    final titleStyle = (baseTitle ?? const TextStyle()).copyWith(
      fontSize: phraseSize,
      fontWeight: FontWeight.w700,
      color: Theme.of(context).colorScheme.onSurface,
      fontFamily: 'tt_ramilas',
      height: 1.05,
      shadows: const [
        Shadow(
          color: Color.fromRGBO(255, 255, 255, 0.56),
          blurRadius: 1.8,
          offset: Offset(0, 0.5),
        ),
      ],
    );
    final wordMetadataLine = isWordLemma
        ? dictionaryCardWordMetadataLine(
            card.lemmaWord,
            showGender: showGender,
            showArticle: showArticle,
          )
        : null;
    final hasIpa = showIpaAndWordInfo &&
        card.ipa != null &&
        card.ipa!.trim().isNotEmpty;
    final hasWordMeta = showIpaAndWordInfo &&
        wordMetadataLine != null &&
        wordMetadataLine.isNotEmpty;
    final metaText = [
      if (hasIpa) '/${card.ipa}/',
      if (hasWordMeta) wordMetadataLine,
    ].join(' · ');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            children: [
              if (includeFlag) ...[
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: Transform.translate(
                      offset: const Offset(0, -3),
                      child: LanguageFlagWidget(
                        languageCode: languageCode,
                        size: overlayFlagSize,
                      ),
                    ),
                  ),
                ),
              ],
              TextSpan(
                text: (langNorm == 'ev'
                        ? displayTitleLines.map(transcribeToTengwar)
                        : displayTitleLines)
                    .join(isWordLemma ? '  ·  ' : '\n'),
                style: titleStyle.copyWith(
                  fontFamily: langNorm == 'ev' ? 'TengwarAnnatar' : 'tt_ramilas',
                ),
              ),
              if (secondaryDisplayTitle != null) ...[
                TextSpan(
                  text: '  ·  ',
                  style: titleStyle.copyWith(
                    fontFamily: 'tt_ramilas',
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.72),
                  ),
                ),
                if (includeFlag)
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: Transform.translate(
                        offset: const Offset(0, -3),
                        child: LanguageFlagWidget(
                          languageCode: secondaryLanguageCode!,
                          size: overlayFlagSize,
                        ),
                      ),
                    ),
                  ),
                TextSpan(
                  text: secondaryLangNorm == 'ev'
                      ? transcribeToTengwar(secondaryDisplayTitle)
                      : secondaryDisplayTitle,
                  style: titleStyle.copyWith(
                    fontFamily:
                        secondaryLangNorm == 'ev' ? 'TengwarAnnatar' : 'tt_ramilas',
                  ),
                ),
              ],
              if (showAudioButton && card.id != 0) ...[
                const TextSpan(text: ' '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: LemmaAudioPlayer(
                    lemmaId: card.id,
                    audioPath: card.audioPath,
                    term: card.translation,
                    description: card.description,
                    languageCode: card.languageCode,
                    iconSize: 18.0,
                    showLoadingIndicator: true,
                    alwaysShowVolumeIcon: true,
                    autoPlay: autoPlayAudio,
                  ),
                ),
              ],
            ],
          ),
          textAlign: centered ? TextAlign.center : TextAlign.start,
        ),
        if (metaText.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            metaText,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontSize: AppTypography.scaleFontSize(13),
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.78),
                  shadows: const [
                    Shadow(
                      color: Color.fromRGBO(255, 255, 255, 0.48),
                      blurRadius: 1.5,
                      offset: Offset(0, 0.45),
                    ),
                  ],
                ),
          ),
        ],
      ],
    );
  }
}

class MissingLemmaRow extends StatelessWidget {
  static const String placeholderText = 'Lemma to be retrieved';
  static const String generateButtonText = 'Generate';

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
    final theme = Theme.of(context);
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        LanguageFlagWidget(
          languageCode: languageCode,
          size: 18,
        ),
        const SizedBox(width: 8),
        if (!showButton)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              placeholderText,
              style: _placeholderStyle(context),
              textAlign: centeredLayout ? TextAlign.center : TextAlign.start,
            ),
          ),
        if (showButton)
          Flexible(
            child: OutlinedButton.icon(
              onPressed: isGenerating ? null : onGeneratePressed,
              icon: isGenerating
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.primary,
                      ),
                    )
                  : Icon(
                      Icons.auto_awesome_rounded,
                      size: 15,
                      color: theme.colorScheme.primary,
                    ),
              label: Text(
                generateButtonText,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: theme.colorScheme.primary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                side: BorderSide(
                  color: theme.colorScheme.primary.withValues(alpha: 0.35),
                ),
                backgroundColor:
                    theme.colorScheme.primary.withValues(alpha: 0.06),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
              ),
            ),
          ),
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

  /// Overrides native language for “shared single script” sizing (see [learningFontSizingContextFromSessionCodes]).
  /// When null, uses [AuthProvider.currentUser.langNative].
  final String? nativeLanguageCodeForScriptSizing;

  /// Non-null: only these script codes are shown for the learning language (see Cards filter).
  final List<String>? enabledLearningScriptCodes;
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
  final bool showGrammarBreakdownButton;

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
    this.showDescription = true,
    this.showExampleSentence = true,
    this.showExtraInfo = true,
    this.showGender = true,
    this.showArticle = true,
    this.mutedTitle = false,
    this.showGrammarTags = true,
    this.showAudio = true,
    this.inlineLemmaAudioAfterTitle = false,
    this.showGrammarBreakdownButton = true,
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
    final titleLarge = Theme.of(context).textTheme.titleLarge;
    final baseSize =
        AppTypography.scaleFontSize((titleLarge?.fontSize ?? 22) * 0.95);
    final isWordLemma = widget.card.id != 0 && widget.card.entryKind == 'word';
    final phraseSize = isWordLemma ? baseSize * widget.wordTitleScale : baseSize * 1.00;
    final baseStyle = titleLarge?.copyWith(
      fontSize: phraseSize,
    );
    return baseStyle?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        ) ??
        TextStyle(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        );
  }

  TextStyle? _getPlaceholderTitleStyle(BuildContext context) {
    return Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w400,
          fontStyle: FontStyle.italic,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
  }

  /// One entry per visible script row; [scriptName]/[scriptCode] empty when unknown
  /// or when title overrides disable DB-level sizing.
  List<
      ({
        String text,
        String scriptName,
        String scriptCode,
        double? learningFontSize,
      })> _lemmaTitleDbRows({
    required bool isPlaceholder,
    required bool useFullCardScriptRowsForTitle,
    required List<DictionaryCardScriptText> displayScriptTexts,
    required List<DictionaryCardScriptText> metaScriptTexts,
    required String displayPrimaryText,
    required List<String> displaySecondaryScriptTexts,
  }) {
    ({
      String scriptName,
      String scriptCode,
      double? learningFontSize,
    }) metaForSecondaryIndex(int secondaryIndex) {
      if (metaScriptTexts.isEmpty) {
        return (scriptName: '', scriptCode: '', learningFontSize: null);
      }
      final row = secondaryIndex + 1 < metaScriptTexts.length
          ? metaScriptTexts[secondaryIndex + 1]
          : metaScriptTexts.first;
      return (
        scriptName: row.scriptName.trim(),
        scriptCode: row.scriptCode.trim(),
        learningFontSize: row.learningFontSize,
      );
    }

    if (!useFullCardScriptRowsForTitle || displayScriptTexts.isEmpty) {
      final out = <
          ({
            String text,
            String scriptName,
            String scriptCode,
            double? learningFontSize,
          })>[];
      if (metaScriptTexts.isEmpty) {
        out.add((
          text: displayPrimaryText,
          scriptName: '',
          scriptCode: '',
          learningFontSize: null,
        ));
      } else {
        final m0 = metaScriptTexts.first;
        out.add((
          text: displayPrimaryText,
          scriptName: m0.scriptName.trim(),
          scriptCode: m0.scriptCode.trim(),
          learningFontSize: m0.learningFontSize,
        ));
      }
      var i = 0;
      for (final s in displaySecondaryScriptTexts) {
        final m = metaForSecondaryIndex(i);
        out.add((
          text: s,
          scriptName: m.scriptName,
          scriptCode: m.scriptCode,
          learningFontSize: m.learningFontSize,
        ));
        i++;
      }
      return out;
    }
    final primaryRaw =
        HtmlEntityDecoder.decode(displayScriptTexts.first.text.trim());
    final pDisplay =
        isPlaceholder ? primaryRaw : dictionaryLemmaSentenceCase(primaryRaw);
    final rows = <
        ({
          String text,
          String scriptName,
          String scriptCode,
          double? learningFontSize,
        })>[
      (
        text: pDisplay,
        scriptName: displayScriptTexts.first.scriptName,
        scriptCode: displayScriptTexts.first.scriptCode,
        learningFontSize: displayScriptTexts.first.learningFontSize,
      ),
    ];
    for (final row in displayScriptTexts.skip(1)) {
      final dec = HtmlEntityDecoder.decode(row.text.trim());
      if (dec.isEmpty || dec == primaryRaw.trim()) continue;
      final d = isPlaceholder ? dec : dictionaryLemmaSentenceCase(dec);
      rows.add((
        text: d,
        scriptName: row.scriptName,
        scriptCode: row.scriptCode,
        learningFontSize: row.learningFontSize,
      ));
    }
    return rows;
  }

  LearningFontSizingContext? _learningFontSizingContext(
    BuildContext context, {
    required bool enableForLearningLemma,
  }) {
    if (!enableForLearningLemma) return null;
    final learn = widget.targetLanguageCodeForScriptFilter?.trim();
    if (learn == null || learn.isEmpty) return null;
    final native = widget.nativeLanguageCodeForScriptSizing ??
        context.read<AuthProvider?>()?.currentUser?.langNative;
    return learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: learn,
      sessionNativeLanguageCode: native,
    );
  }

  List<InlineSpan> _buildLemmaTitleRichChildren(
    BuildContext context, {
    required bool isPlaceholder,
    required TextStyle? displayTitleStyle,
    required bool applyLearningDbFontSizingToTitle,
    required bool useFullCardScriptRowsForTitle,
    required LearningFontSizingContext? learningFontSizingContext,
    required List<DictionaryCardScriptText> displayScriptTexts,
    required List<DictionaryCardScriptText> metaScriptTexts,
    required String displayPrimaryText,
    required List<String> displaySecondaryScriptTexts,
    required bool isPhraseOrSentence,
    required bool forceSecondaryInline,
    required bool forceSecondaryOnNewLine,
    required Color? titlePrimaryColor,
    required Color? titleSecondaryColor,
  }) {
    final useTengwar =
        widget.languageCode.toLowerCase() == 'ev' && !isPlaceholder;
    final baseTitleStyle = _getTitleTextStyle(context);
    final syncedFlagSize =
        ((displayTitleStyle ?? baseTitleStyle).fontSize ?? 22) * 1;
    final dotStyle = displayTitleStyle?.copyWith(
          fontSize: baseTitleStyle.fontSize,
          color: Theme.of(context)
              .colorScheme
              .onSurface
              .withValues(alpha: 0.36),
        ) ??
        baseTitleStyle;
    final rows = _lemmaTitleDbRows(
      isPlaceholder: isPlaceholder,
      useFullCardScriptRowsForTitle: useFullCardScriptRowsForTitle,
      displayScriptTexts: displayScriptTexts,
      metaScriptTexts: metaScriptTexts,
      displayPrimaryText: displayPrimaryText,
      displaySecondaryScriptTexts: displaySecondaryScriptTexts,
    );
    final children = <InlineSpan>[
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.only(right: 8.0),
          child: Transform.translate(
            offset: const Offset(0, -3),
            child: LanguageFlagWidget(
              languageCode: widget.languageCode,
              size: syncedFlagSize.clamp(16.0, 34.0),
            ),
          ),
        ),
      ),
    ];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (i > 0) {
        if (!isPhraseOrSentence || forceSecondaryInline) {
          if (!forceSecondaryOnNewLine) {
            children.add(TextSpan(text: '  ·  ', style: dotStyle));
          }
        }
        if ((isPhraseOrSentence && !forceSecondaryInline) ||
            forceSecondaryOnNewLine) {
          children.add(const TextSpan(text: '\n'));
        }
      }
      final rawText = row.text;
      final showText =
          useTengwar ? transcribeToTengwar(rawText) : rawText;
      final secondaryIndex = i - 1;
      final Color? rowColor = i == 0
          ? titlePrimaryColor
          : titleSecondaryColor ??
              Theme.of(context).colorScheme.onSurface.withValues(
                    alpha: (0.58 - (secondaryIndex * 0.10)).clamp(0.28, 0.58),
                  );
      children.add(
        TextSpan(
          text: showText,
          style: scriptScaledLemmaTextStyle(
            displayTitleStyle ?? baseTitleStyle,
            scriptName: row.scriptName.isEmpty ? null : row.scriptName,
            scriptCode: row.scriptCode.isEmpty ? null : row.scriptCode,
            learningFontSizeFromApi: row.learningFontSize,
            disableScaling: useTengwar,
            applyDbScriptSizing: applyLearningDbFontSizingToTitle,
            learningFontSizingContext: learningFontSizingContext,
          ).copyWith(
            color: rowColor,
            fontFamily: useTengwar ? 'TengwarAnnatar' : null,
          ),
        ),
      );
    }
    return children;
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

  String _toSentenceCase(String value) => dictionaryLemmaSentenceCase(value);
  String _singleLineWordText(String value) =>
      value.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();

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
    final entryKindNorm = widget.card.entryKind?.trim().toLowerCase();
    final isWordLemma = !isPlaceholder && entryKindNorm == 'word';
    final isPhraseOrSentence = !isPlaceholder &&
        (entryKindNorm == 'phrase' || entryKindNorm == 'sentence');
    final showGrammarBreakdown =
        widget.showGrammarBreakdownButton && !isWordLemma;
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
    final hasIpaString = widget.showIpa &&
        widget.card.ipa != null &&
        widget.card.ipa!.isNotEmpty;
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
    final baseTitleStyle = _getTitleTextStyle(context);
    final syncedAudioIconSize =
        ((displayTitleStyle ?? baseTitleStyle).fontSize ?? 22).clamp(16.0, 34.0);
    final displayPrimaryText =
        (isPlaceholder || widget.titlePrimaryOverride != null)
            ? primaryScriptText
            : _toSentenceCase(primaryScriptText);
    final displaySecondaryScriptTexts = isPlaceholder
        ? secondaryScriptTexts
        : widget.titleSecondaryOverride != null
            ? secondaryScriptTexts
            : secondaryScriptTexts.map(_toSentenceCase).toList(growable: false);
    final normalizedPrimaryText = isWordLemma
        ? _singleLineWordText(displayPrimaryText)
        : displayPrimaryText;
    final normalizedSecondaryTexts = isWordLemma
        ? displaySecondaryScriptTexts
            .map(_singleLineWordText)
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
    final learningFontSizingContext = _learningFontSizingContext(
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
                        _getTitleTextStyle(context),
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
                  style: _getTitleTextStyle(context).copyWith(
                    color: widget.topLineColor ??
                        Theme.of(context).colorScheme.onSurface,
                  ),
                ),
          const SizedBox(height: 2),
        ],
        widget.showTitle && widget.isEditing && widget.translationController != null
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
            : widget.showTitle
                ? GestureDetector(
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
                            ..._buildLemmaTitleRichChildren(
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
                              titlePrimaryColor: widget.titlePrimaryColor,
                              titleSecondaryColor: widget.titleSecondaryColor,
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
                                        audioPath: widget.card.audioPath,
                                        term: widget.card.translation,
                                        description: widget.card.description,
                                        languageCode: widget.card.languageCode,
                                        onAudioUrlUpdated: widget.onAudioUrlUpdated,
                                        iconSize: syncedAudioIconSize,
                                        showLoadingIndicator: true,
                                        alwaysShowVolumeIcon: true,
                                        enableForceRefreshOnLongPress: isAdminUser,
                                        autoPlay: widget.lemmaAudioAutoPlay,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                        textAlign: isCenteredLayout
                            ? TextAlign.center
                            : TextAlign.start,
                        maxLines: isWordLemma ? 1 : null,
                        softWrap: !isWordLemma,
                        overflow:
                            isWordLemma ? TextOverflow.ellipsis : TextOverflow.visible,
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
                      if (hasIpaString) '/${widget.card.ipa}/',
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
                showLoadingIndicator: true,
                alwaysShowVolumeIcon: true,
                enableForceRefreshOnLongPress: isAdminUser,
                autoPlay: widget.lemmaAudioAutoPlay,
              ),
            ),
        ],
        if ((widget.card.description != null &&
                widget.card.description!.isNotEmpty &&
                widget.showDescription) ||
            (widget.card.id != 0 && showGrammarBreakdown)) ...[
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

}

/// Sentence-case the first cased letter (same behavior as the lemma title line).
String dictionaryLemmaSentenceCase(String value) {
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

/// Ordered script rows for a card, matching [LanguageLemmaWidget] / primary title logic.
List<DictionaryCardScriptText> dictionaryCardResolvedScriptTextRows({
  required DictionaryCard card,
  required String languageCode,
  bool suppressScriptTexts = false,
  String? targetLanguageCodeForScriptFilter,
  List<String>? enabledLearningScriptCodes,
}) {
  final tFilter = targetLanguageCodeForScriptFilter?.trim().toLowerCase();
  final langNorm = languageCode.trim().toLowerCase();
  final applyScriptFilter = tFilter != null &&
      tFilter.isNotEmpty &&
      langNorm == tFilter &&
      enabledLearningScriptCodes != null;
  var scriptTexts = suppressScriptTexts
      ? <DictionaryCardScriptText>[]
      : card.scriptTexts
            .where((row) => row.text.trim().isNotEmpty)
            .toList()
        ..sort((a, b) {
          if (a.isDefault != b.isDefault) {
            return a.isDefault ? -1 : 1;
          }
          return a.learningOrder.compareTo(b.learningOrder);
        });
  if (applyScriptFilter) {
    final allow = enabledLearningScriptCodes
        .map((c) => c.trim().toLowerCase())
        .where((c) => c.isNotEmpty)
        .toSet();
    scriptTexts = scriptTexts
        .where((row) => allow.contains(row.scriptCode.trim().toLowerCase()))
        .toList();
  }
  return scriptTexts;
}

/// Primary visible lemma string (default script line or [translation]), matching [LanguageLemmaWidget] title logic.
String dictionaryCardPrimaryTitleText({
  required DictionaryCard card,
  required String languageCode,
  bool suppressScriptTexts = false,
  String? targetLanguageCodeForScriptFilter,
  List<String>? enabledLearningScriptCodes,
}) {
  final titleText = HtmlEntityDecoder.decode(card.translation);
  final scriptTexts = dictionaryCardResolvedScriptTextRows(
    card: card,
    languageCode: languageCode,
    suppressScriptTexts: suppressScriptTexts,
    targetLanguageCodeForScriptFilter: targetLanguageCodeForScriptFilter,
    enabledLearningScriptCodes: enabledLearningScriptCodes,
  );
  if (scriptTexts.isNotEmpty) {
    return HtmlEntityDecoder.decode(scriptTexts.first.text.trim());
  }
  return titleText;
}

/// DB script metadata for the primary visible line (first resolved script row).
({String? scriptName, String? scriptCode, double? learningFontSize})
    dictionaryCardPrimaryScriptMeta({
  required DictionaryCard card,
  required String languageCode,
  bool suppressScriptTexts = false,
  String? targetLanguageCodeForScriptFilter,
  List<String>? enabledLearningScriptCodes,
}) {
  final scriptTexts = dictionaryCardResolvedScriptTextRows(
    card: card,
    languageCode: languageCode,
    suppressScriptTexts: suppressScriptTexts,
    targetLanguageCodeForScriptFilter: targetLanguageCodeForScriptFilter,
    enabledLearningScriptCodes: enabledLearningScriptCodes,
  );
  if (scriptTexts.isEmpty) {
    return (scriptName: null, scriptCode: null, learningFontSize: null);
  }
  final r = scriptTexts.first;
  return (
    scriptName: r.scriptName,
    scriptCode: r.scriptCode,
    learningFontSize: r.learningFontSize,
  );
}
