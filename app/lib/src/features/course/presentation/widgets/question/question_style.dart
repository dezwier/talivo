import 'package:flutter/material.dart';

/// The colours of an answered question: green right, red wrong, gold for a match picked.
const Color kQuestionCorrectTint = Color(0xFF5F9F74);
const Color kQuestionSelectGold = Color.fromARGB(255, 223, 175, 17);

Color questionCorrectFill(ColorScheme scheme) =>
    Color.alphaBlend(kQuestionCorrectTint.withValues(alpha: 0.22), scheme.surfaceContainerHighest);

Color questionWrongFill(ColorScheme scheme) =>
    Color.alphaBlend(Colors.red.withValues(alpha: 0.22), scheme.surfaceContainerHighest);

Color questionSelectedFill(ColorScheme scheme) =>
    Color.alphaBlend(kQuestionSelectGold.withValues(alpha: 0.48), scheme.surfaceContainerHighest);

/// Card and question text: the learned language's words come in single backticks (`` `lo` ``)
/// and show as small badges, as in the old quiz. Everything else is plain text.
class QuestionText extends StatelessWidget {
  const QuestionText(this.data, {super.key, this.style, this.textAlign = TextAlign.center});

  final String data;
  final TextStyle? style;
  final TextAlign textAlign;

  static const badgeKeyPrefix = 'question-text-badge';

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final parts = data.split('`');
    // An odd number of backticks leaves the last one unmatched: show the text as it is.
    if (parts.length < 3 || parts.length.isEven) {
      return Text(data, style: base, textAlign: textAlign);
    }
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          for (var i = 0; i < parts.length; i++)
            if (i.isEven)
              TextSpan(text: parts[i])
            else
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: _Badge(text: parts[i], style: base),
              ),
        ],
      ),
      textAlign: textAlign,
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: ValueKey<String>('${QuestionText.badgeKeyPrefix}:$text'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          text,
          style: style.copyWith(
            fontWeight: FontWeight.w500,
            height: 1.15,
            color: style.color ?? scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
