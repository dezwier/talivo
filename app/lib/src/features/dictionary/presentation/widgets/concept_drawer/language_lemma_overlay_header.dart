import 'package:flutter/material.dart';
import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:archipelago/src/utils/ipa_utils.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_widget.dart'
    show
        dictionaryCardResolvedScriptTextRows,
        dictionaryCardPrimaryTitleText,
        dictionaryLemmaSentenceCase,
        dictionaryCardVariantLine,
        dictionaryCardWordMetadataLine;

/// Glassy translucent header used by the dictionary concept drawer when
/// hovering a card image. Renders the primary lemma phrase (with optional
/// secondary language phrase, flag, audio button) and the IPA / word metadata
/// line below.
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
    final secondaryLangNorm = secondaryLanguageCode?.trim().toLowerCase() ?? '';
    final secondaryRawTitle =
        secondaryCard == null || secondaryLanguageCode == null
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
    final baseSize =
        AppTypography.scaleFontSize((baseTitle?.fontSize ?? 22) * 0.95);
    final phraseSize = isWordLemma ? baseSize * 1.28 : baseSize * 1.00;
    final overlayFlagSize = phraseSize.clamp(20.0, 36.0);
    final titleStyle = (baseTitle ?? const TextStyle()).copyWith(
      fontSize: phraseSize,
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.onSurface,
      fontFamily: AppTypography.wordFontFamily,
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
    final hasIpa = showIpaAndWordInfo && normalizeIpa(card.ipa).isNotEmpty;
    final hasWordMeta = showIpaAndWordInfo &&
        wordMetadataLine != null &&
        wordMetadataLine.isNotEmpty;
    final variantLine = isWordLemma
        ? dictionaryCardVariantLine(card.lemmaWord, AppLocalizations.of(context)!)
        : null;
    final metaText = [
      // Elvish is drawn in Tengwar: its Latin spelling leads the line under the word.
      if (langNorm == 'ev') displayTitleLines.join(' · '),
      if (variantLine != null) variantLine,
      if (hasIpa) formatIpaForDisplay(card.ipa),
      if (hasWordMeta) wordMetadataLine,
    ].join(' · ');

    final overlayTitleLines = (langNorm == 'ev'
            ? displayTitleLines.map(transcribeToTengwar)
            : displayTitleLines)
        .toList(growable: false);
    final overlayTitleStyle = titleStyle.copyWith(
      fontFamily: langNorm == 'ev' ? 'TengwarAnnatar' : AppTypography.wordFontFamily,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final joinInline = !isWordLemma
                ? false
                : _overlayWordScriptsFitInline(
                    context,
                    lines: overlayTitleLines,
                    style: overlayTitleStyle,
                    maxWidth: constraints.maxWidth,
                    leadingChromeWidth: includeFlag ? overlayFlagSize + 8 : 0,
                    trailingChromeWidth:
                        showAudioButton && card.id != 0 ? 18 : 0,
                  );
            return Text.rich(
              TextSpan(
                children: [
                  if (includeFlag)
                    languageFlagSpan(
                      languageCode: languageCode,
                      size: overlayFlagSize,
                      style: overlayTitleStyle,
                      gap: 8,
                    ),
                  TextSpan(
                    text: overlayTitleLines.join(
                      joinInline ? '  ·  ' : '\n',
                    ),
                    style: overlayTitleStyle,
                  ),
                  if (secondaryDisplayTitle != null) ...[
                    TextSpan(
                      text: '  ·  ',
                      style: titleStyle.copyWith(
                        fontFamily: AppTypography.wordFontFamily,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.72),
                      ),
                    ),
                    if (includeFlag)
                      languageFlagSpan(
                        languageCode: secondaryLanguageCode!,
                        size: overlayFlagSize,
                        style: titleStyle.copyWith(
                          fontFamily: secondaryLangNorm == 'ev'
                              ? 'TengwarAnnatar'
                              : AppTypography.wordFontFamily,
                        ),
                        gap: 8,
                      ),
                    TextSpan(
                      text: secondaryLangNorm == 'ev'
                          ? transcribeToTengwar(secondaryDisplayTitle)
                          : secondaryDisplayTitle,
                      style: titleStyle.copyWith(
                        fontFamily: secondaryLangNorm == 'ev'
                            ? 'TengwarAnnatar'
                            : AppTypography.wordFontFamily,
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
                        alwaysShowVolumeIcon: true,
                        autoPlay: autoPlayAudio,
                      ),
                    ),
                  ],
                ],
              ),
              textAlign: centered ? TextAlign.center : TextAlign.start,
              overflow: TextOverflow.visible,
            );
          },
        ),
        if (metaText.isNotEmpty) ...[
          const SizedBox(height: 1),
          Text(
            metaText,
            textAlign: centered ? TextAlign.center : TextAlign.start,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontFamily: AppTypography.ipaFontFamily,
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

bool _overlayWordScriptsFitInline(
  BuildContext context, {
  required List<String> lines,
  required TextStyle style,
  required double maxWidth,
  required double leadingChromeWidth,
  required double trailingChromeWidth,
}) {
  if (lines.length <= 1) return true;
  if (!maxWidth.isFinite || maxWidth <= 0) return true;
  final painter = TextPainter(
    text: TextSpan(text: lines.join('  ·  '), style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: 1,
  )..layout();
  final total = painter.width + leadingChromeWidth + trailingChromeWidth + 1;
  painter.dispose();
  return total <= maxWidth;
}
