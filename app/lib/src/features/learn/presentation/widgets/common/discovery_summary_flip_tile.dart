import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/concept_image_bottom_fade_overlay.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/common_widgets/talivo_turnable_card_look.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/concept_image_widget.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/constants/script_font_scales.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';

/// Compact turnable summary tile: learning (front) / native (back), image + flag + term [+ audio on front].
class DiscoverySummaryFlipTile extends StatelessWidget {
  const DiscoverySummaryFlipTile({
    super.key,
    required this.item,
    this.nativeLanguage,
    this.learningLanguage,
    this.learningFontSizingContext,
  });

  final PairedDictionaryItem item;
  final String? nativeLanguage;
  final String? learningLanguage;
  final LearningFontSizingContext? learningFontSizingContext;

  static const double _radius = 12;

  static DictionaryCard? learningCardFor(
    PairedDictionaryItem item,
    String? learningLanguage,
  ) {
    final code = learningLanguage?.trim().toLowerCase();
    if (code != null && code.isNotEmpty) {
      final c = item.getCardByLanguage(code);
      if (c != null) return c;
    }
    return item.cards.isNotEmpty ? item.cards.first : null;
  }

  static DictionaryCard? nativeCardFor(
    PairedDictionaryItem item,
    String? nativeLanguage,
  ) {
    final code = nativeLanguage?.trim().toLowerCase();
    if (code != null && code.isNotEmpty) {
      final c = item.getCardByLanguage(code);
      if (c != null) return c;
    }
    if (item.cards.length > 1) return item.cards[1];
    return null;
  }

  static String displayTerm(DictionaryCard card) {
    final t = card.translation.trim();
    if (t.isEmpty) return '—';
    final lc = card.languageCode.toLowerCase();
    return lc == 'ev' ? transcribeToTengwar(t) : t;
  }

  static TextStyle termStyleFor(BuildContext context, DictionaryCard card) {
    final baseFontSize = Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14;
    final isWord = card.entryKind == 'word';
    final fontScale = isWord ? 1.36 : 1.18;
    final base = Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: baseFontSize * fontScale,
          fontWeight: FontWeight.w500,
          color: Theme.of(context)
              .colorScheme
              .onSurface
              .withValues(alpha: 0.78),
          height: 1.35,
          fontFamily: 'tt_ramilas',
        );
    if (card.languageCode.toLowerCase() == 'ev') {
      return base?.copyWith(fontFamily: 'TengwarAnnatar') ?? const TextStyle();
    }
    return base ?? const TextStyle();
  }

  /// First script row with metadata (matches [DictionaryCard.scriptTextsFromLemmaJson] payloads).
  static ({String? scriptName, String? scriptCode, double? learningFontSize})
      primaryScriptMetaForCard(
    DictionaryCard card,
  ) {
    for (final row in card.scriptTexts) {
      final name = row.scriptName.trim();
      final code = row.scriptCode.trim();
      if (name.isEmpty && code.isEmpty) continue;
      return (
        scriptName: name.isEmpty ? null : name,
        scriptCode: code.isEmpty ? null : code,
        learningFontSize: row.learningFontSize,
      );
    }
    return (scriptName: null, scriptCode: null, learningFontSize: null);
  }

  /// Base tile style with DB script multiplier when [card] is the session learning language.
  static TextStyle termStyleForLayoutIntrinsic(
    BuildContext context,
    DictionaryCard card,
    String? learningLanguage, {
    LearningFontSizingContext? learningFontSizingContext,
  }) {
    final base = termStyleFor(context, card);
    final ev = card.languageCode.toLowerCase() == 'ev';
    final applySizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: card.languageCode.trim().toLowerCase(),
      sessionLearningLanguageCode: learningLanguage?.trim().toLowerCase(),
      entryKind: card.entryKind,
    );
    final m = primaryScriptMetaForCard(card);
    return scriptScaledLemmaTextStyle(
      base,
      scriptName: m.scriptName,
      scriptCode: m.scriptCode,
      learningFontSizeFromApi: m.learningFontSize,
      disableScaling: ev,
      applyDbScriptSizing: applySizing,
      learningFontSizingContext: learningFontSizingContext,
    );
  }

  /// Height of one face (padding + square image + gap + lemma row) for a given tile width.
  /// Used to size the summary grid so all four cells match the tallest content (no overflow).
  static double intrinsicTileHeightForCellWidth(
    BuildContext context,
    double cellOuterWidth, {
    required PairedDictionaryItem item,
    String? nativeLanguage,
    String? learningLanguage,
    LearningFontSizingContext? learningFontSizingContext,
  }) {
    if (cellOuterWidth <= 1) return 200;
    // Image is flush with the top/left/right edges; only the lemma row gets
    // horizontal padding and a bottom inset.
    const horizontalTextPadding = 8.0;
    const gapBelowImage = _lemmaTopGap;
    const bottomPadding = _lemmaBottomInset;
    // Small slack so real Text.rich (flag + inline audio) does not overflow; avoid
    // over-reserving width which inflates wrapped line count and total height.
    const layoutSlack = 3.0;

    final imageH = cellOuterWidth;
    final innerW = cellOuterWidth - 2 * horizontalTextPadding;

    final learning = learningCardFor(item, learningLanguage);
    final native = nativeCardFor(item, nativeLanguage);

    double textBlockHeight(
      DictionaryCard? card, {
      required bool showAudio,
    }) {
      if (card == null) return 22;
      // Use nearly full tile width for wrapping: Text.rich shares the first line with
      // small widgets; over-narrow maxWidth inflates line count and total height.
      final maxTextW = math.max(40.0, innerW - layoutSlack);
      final term = displayTerm(card);
      final style = termStyleForLayoutIntrinsic(
        context,
        card,
        learningLanguage,
        learningFontSizingContext: learningFontSizingContext,
      );
      final tp = TextPainter(
        text: TextSpan(text: term, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout(maxWidth: maxTextW);

      var estimated = tp.height;
      if (showAudio) {
        // Front side uses inline flag + audio on the first line, so available text
        // width there is smaller than subsequent lines. If the first line is tight,
        // add one line-height to avoid underestimating and bottom overflow.
        final firstLineBudget = math.max(
          24.0,
          maxTextW -
              (_inlineFlagSize + 6 + _termToAudioGap + _inlineAudioIconSize),
        );
        final lines = tp.computeLineMetrics();
        if (lines.isNotEmpty) {
          final first = lines.first;
          if (first.width > firstLineBudget + 0.5) {
            estimated += first.height;
          }
        }
      }
      return estimated;
    }

    final textH = math.max(
      textBlockHeight(learning, showAudio: true),
      textBlockHeight(native, showAudio: false),
    );
    return imageH + gapBelowImage + textH + bottomPadding + layoutSlack;
  }

  DictionaryCard? _learningCard() => learningCardFor(item, learningLanguage);

  DictionaryCard? _nativeCard() => nativeCardFor(item, nativeLanguage);

  String _displayTerm(DictionaryCard card) => displayTerm(card);

  TextStyle _termStyle(BuildContext context, DictionaryCard card) =>
      termStyleFor(context, card);

  static const double _inlineFlagSize = 16;
  static const double _inlineAudioIconSize = 16;
  /// Visual breathing room between the lemma term and the inline audio button.
  static const double _termToAudioGap = 8;
  static const double _lemmaTopGap = 4;
  static const double _lemmaBottomInset = 2;

  Widget _inlineLemmaLine(
    BuildContext context, {
    required DictionaryCard card,
    required bool showAudio,
  }) {
    final termStyle = _termStyle(context, card);
    final ev = card.languageCode.toLowerCase() == 'ev';
    final applySizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: card.languageCode.trim().toLowerCase(),
      sessionLearningLanguageCode: learningLanguage?.trim().toLowerCase(),
      entryKind: card.entryKind,
    );
    final meta = DiscoverySummaryFlipTile.primaryScriptMetaForCard(card);
    final termSpans = textSpansForSingleScriptPhrase(
      _displayTerm(card),
      termStyle,
      scriptName: meta.scriptName,
      scriptCode: meta.scriptCode,
      learningFontSizeFromApi: meta.learningFontSize,
      useTengwarFont: ev,
      applyDbScriptSizing: applySizing,
      learningFontSizingContext: learningFontSizingContext,
    );
    final children = <InlineSpan>[
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: LanguageFlagWidget(
          languageCode: card.languageCode,
          size: _inlineFlagSize,
        ),
      ),
      const WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: SizedBox(width: 6, height: 0),
      ),
      ...termSpans,
    ];
    if (showAudio) {
      children.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(left: _termToAudioGap),
            child: LemmaAudioPlayer(
              key: ValueKey<String>(
                  'summary_audio_${item.conceptId}_${card.id}'),
              lemmaId: card.id,
              audioPath: card.audioPath,
              term: card.translation,
              description: card.description,
              languageCode: card.languageCode,
              useTermOverrideWhenGenerating: true,
              iconSize: _inlineAudioIconSize,
              alwaysShowVolumeIcon: true,
            ),
          ),
        ),
      );
    }
    return Text.rich(
      TextSpan(children: children),
      textAlign: TextAlign.center,
      textHeightBehavior: kScriptAwareRichTextHeightBehavior,
    );
  }

  Widget _face(
    BuildContext context, {
    required DictionaryCard? card,
    required bool showAudio,
    required bool fillCellHeight,
  }) {
    final theme = Theme.of(context);
    // [TurnableCard] already clips the face with [_radius]. The image must
    // not add its own inner radius ([ConceptImageWidget] default r=8) or the
    // top looks misaligned and the bottom keeps unwanted rounding.
    final imageBlock = AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = constraints.maxWidth;
          return Stack(
            fit: StackFit.expand,
            children: [
              ConceptImageWidget(
                item: item,
                showEditButtons: false,
                onEditButtonsChanged: () {},
                edgeToEdge: true,
                size: side > 0 ? side : 185.0,
              ),
              const Positioned.fill(
                child: ConceptImageBottomFadeOverlay(),
              ),
            ],
          );
        },
      ),
    );
    final lemmaContent = Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, _lemmaBottomInset),
      child: card != null
          ? _inlineLemmaLine(
              context,
              card: card,
              showAudio: showAudio,
            )
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Text(
                '—',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
            ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: fillCellHeight ? MainAxisSize.max : MainAxisSize.min,
        children: [
          imageBlock,
          if (fillCellHeight)
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: _lemmaTopGap),
                  child: lemmaContent,
                ),
              ),
            )
          else ...[
            const SizedBox(height: _lemmaTopGap),
            lemmaContent,
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final learning = _learningCard();
    final native = _nativeCard();
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final w = constraints.maxWidth;
        final fill = h.isFinite && h > 0 && w.isFinite && w > 0;
        final turnable = TurnableCard(
          resetIdentity: item.conceptId,
          borderRadius: _radius,
          decoration: talivoTurnableCardDecoration(_radius),
          faceOverlay: talivoTurnableCardFaceOverlay(_radius),
          outerPadding: EdgeInsets.zero,
          fixedFaceHeight: fill ? h : null,
          front: _face(
            context,
            card: learning,
            showAudio: learning != null,
            fillCellHeight: fill,
          ),
          back: _face(
            context,
            card: native,
            showAudio: false,
            fillCellHeight: fill,
          ),
        );
        return fill ? SizedBox(width: w, height: h, child: turnable) : turnable;
      },
    );
  }
}
