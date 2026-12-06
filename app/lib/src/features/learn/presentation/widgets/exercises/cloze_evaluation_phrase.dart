import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/learn/presentation/cloze_evaluation.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:flutter/material.dart';

const clozeSuccessColor = Color(0xFF5F9F74);
const clozeErrorColor = Color(0xFFC26D78);

/// [input] against [expected]: wrong letters struck through in red, corrections in green.
List<InlineSpan> clozeDiffSpans(
  TextStyle baseStyle, {
  required String input,
  required String expected,
}) {
  return buildGroupedClozeDiffSpans(
    input: input,
    expected: expected,
    matchStyle: baseStyle,
    wrongSpanStyle: baseStyle.copyWith(
      color: clozeErrorColor,
      decoration: TextDecoration.lineThrough,
      decorationColor: clozeErrorColor,
    ),
    correctionSpanStyle: baseStyle.copyWith(
      color: clozeSuccessColor,
      fontWeight: FontWeight.w600,
    ),
  );
}

/// The answered phrase on a cloze exercise's lesson card: the learning-language flag, the
/// answer (green when right, else the diff against [expected]) and the card's audio.
class ClozeEvaluationPhrase extends StatelessWidget {
  const ClozeEvaluationPhrase({
    super.key,
    required this.learningFlagLanguageCode,
    required this.isWord,
    required this.failed,
    required this.input,
    required this.expected,
    this.audioCard,
    this.fullWidth = false,
  });

  final String learningFlagLanguageCode;

  /// Single words show larger.
  final bool isWord;
  final bool failed;
  final String input;
  final String expected;

  /// Plays this card's audio after the phrase, when it has an id.
  final DictionaryCard? audioCard;
  final bool fullWidth;

  TextStyle _titleStyle(BuildContext context) {
    final theme = Theme.of(context);
    final titleLarge = theme.textTheme.titleLarge;
    final baseSize =
        AppTypography.scaleFontSize((titleLarge?.fontSize ?? 22) * 0.95);
    final phraseSize = isWord ? baseSize * 1.28 : baseSize;
    return titleLarge?.copyWith(
          fontSize: phraseSize,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        ) ??
        TextStyle(
          fontSize: phraseSize,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        );
  }

  @override
  Widget build(BuildContext context) {
    final titleStyle = _titleStyle(context);
    final iconSize = (titleStyle.fontSize ?? 22).clamp(16.0, 34.0).toDouble();
    final card = audioCard;
    final spans = <InlineSpan>[
      if (learningFlagLanguageCode.isNotEmpty)
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Transform.translate(
              offset: const Offset(0, -3),
              child: LanguageFlagWidget(
                languageCode: learningFlagLanguageCode,
                size: iconSize,
              ),
            ),
          ),
        ),
      if (failed)
        ...clozeDiffSpans(titleStyle, input: input, expected: expected)
      else
        TextSpan(
          text: expected,
          style: titleStyle.copyWith(color: clozeSuccessColor),
        ),
      if (card != null && card.id != 0) ...[
        const WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox(width: 6),
        ),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox(
            width: iconSize,
            height: iconSize,
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -2),
                child: LemmaAudioPlayer(
                  lemmaId: card.id,
                  audioPath: card.audioPath,
                  term: card.translation,
                  description: card.description,
                  languageCode: card.languageCode,
                  iconSize: iconSize,
                  alwaysShowVolumeIcon: true,
                ),
              ),
            ),
          ),
        ),
      ],
    ];
    final text = Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.center,
      textHeightBehavior: kScriptAwareRichTextHeightBehavior,
    );
    return fullWidth ? SizedBox(width: double.infinity, child: text) : text;
  }
}
