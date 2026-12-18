import 'package:archipelago/src/constants/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Language codes that have a PNG asset in assets/languages/.
const Set<String> _codesWithAssets = {
  'en', 'us', 'es', 'xl', 'it', 'fr', 'de', 'jp', 'nl', 'nd', 'lt', 'pt', 'br',
  'ar', 'eg', 'pd', 'sh', 'ma', 'ae', 'lv', 'ee', 'tr', 'hi',
  'no', 'sv', 'fi',
  'is', 'zh', 'th',
  'da', 'el',
  'pl', 'uk', 'ru', 'he',
  'ro',
  'ev', // Elvish (Sindarin): the One Ring
  'eo',
  'ko', 'id', 'vi', 'bn', 'ur', 'fa', 'sw', 'te', 'mr', 'ta', 'tl', 'ms', 'gu',
  'ca', 'cs', 'hu',
  'hk',
  'wu', 'pa', 'my', 'km', 'ne', 'af', 'si', 'hr', 'bg', 'sk', 'sl', 'sq',
  'am', 'ha', 'yo', 'ig', 'om', 'so', 'mg', 'zu', 'xh', 'ti',
  'jv', 'mn', 'sr', 'bs', 'ga',
  'kn', 'ml', 'or', 'lo', 'ps', 'sd', 'kk', 'uz', 'az', 'ku', 'mk', 'be', 'mt',
  'gd', 'cy',
  'hy', 'ka', 'eu', 'tg', 'ky', 'tk', 'bo', 'ia', 'la',
  'sa', 'ag', 'on', 'mi', 'dt', 'hv',
  'pi', 'oe', 'wy', 'bh', 'cu',
};

/// The ancient and fictional languages, which have no country: their image is an emblem, an
/// object on a transparent ground (the One Ring for Elvish, a dragon egg for High Valyrian...),
/// shown whole and without a flag's frame. Drawn in tool/language_emblems/.
const Set<String> _emblemCodes = {
  'ag', 'bh', 'la', 'wy', 'cu', 'oe', 'on', 'pi', 'sa', // ancient
  'dt', 'ev', 'hv', // fictional
};

/// Whether [code]'s image is an emblem rather than a flag (see [_emblemCodes]).
bool isLanguageEmblem(String? code) => _emblemCodes.contains(code?.toLowerCase());

/// The flag PNG of [code] in assets/languages/, or null when it has none.
String? languageFlagAsset(String? code) {
  final lower = code?.toLowerCase();
  if (lower == null || !_codesWithAssets.contains(lower)) return null;
  return 'assets/languages/$lower.png';
}

/// Shows a language flag PNG from assets/languages/, or a neutral icon if missing.
class LanguageFlagWidget extends StatelessWidget {
  final String languageCode;
  final double size;

  const LanguageFlagWidget({
    super.key,
    required this.languageCode,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) {
    final code = languageCode.toLowerCase();
    final asset = languageFlagAsset(code);
    if (asset != null) {
      final flag = Image.asset(
        asset,
        width: size,
        fit: BoxFit.contain,
      );
      // An emblem is an object on a transparent ground: a frame would box it in.
      return isLanguageEmblem(code) ? flag : _framedFlag(context, flag);
    }
    return _framedFlag(
      context,
      Icon(
        Icons.language,
        size: size,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
      ),
    );
  }

  /// Subtle border overlaid on the flag's natural bounds (not a forced square).
  Widget _framedFlag(BuildContext context, Widget flag) {
    final scheme = Theme.of(context).colorScheme;
    final radius = size * 0.12;

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          flag,
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(
                    color: scheme.onSurface.withValues(alpha: 0.30),
                    width: .5,
                    strokeAlign: BorderSide.strokeAlignInside,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A flag before a word, centred on the text's first line: its middle sits at the middle
/// of the capitals (half the cap height above the baseline) for the word font, and at
/// half the font's ascent minus descent for others. The PDF export does the same. Line
/// height and wrapping don't move it.
///
/// [style] is the style of the text after the flag. No text scaling is applied here:
/// the text scales the whole span already.
WidgetSpan languageFlagSpan({
  required String languageCode,
  required double size,
  required TextStyle? style,
  double gap = 6,
}) {
  return WidgetSpan(
    alignment: PlaceholderAlignment.baseline,
    baseline: TextBaseline.alphabetic,
    child: Padding(
      padding: EdgeInsetsDirectional.only(end: gap),
      child: _CentredOnText(
        style: style,
        child: LanguageFlagWidget(languageCode: languageCode, size: size),
      ),
    ),
  );
}

/// Reports a baseline that puts its child's middle on the text's middle.
class _CentredOnText extends SingleChildRenderObjectWidget {
  const _CentredOnText({required this.style, required super.child});

  final TextStyle? style;

  /// Cap height per em of fonts whose line box is not centred on their letters
  /// (room is kept above for stacked accents). Same value as the export's CSS.
  static const Map<String, double> _capHeightPerEm = {
    AppTypography.wordFontFamily: AppTypography.wordFontCapHeight,
  };

  /// Height of the text's middle above its baseline: from the font alone, so the line
  /// height (and how Flutter spreads it) doesn't move the flag.
  double _middle(BuildContext context) {
    final text = DefaultTextStyle.of(context).style.merge(style);
    final capHeight = _capHeightPerEm[text.fontFamily];
    if (capHeight != null) return (text.fontSize ?? 14) * capHeight / 2;
    final painter = TextPainter(
      text: TextSpan(
        text: 'H',
        style: TextStyle(
          fontFamily: text.fontFamily,
          fontFamilyFallback: text.fontFamilyFallback,
          fontSize: text.fontSize,
          fontWeight: text.fontWeight,
          fontStyle: text.fontStyle,
          fontVariations: text.fontVariations,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final line = painter.computeLineMetrics().first;
    painter.dispose();
    return (line.ascent - line.descent) / 2;
  }

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCentredOnText(_middle(context));

  @override
  void updateRenderObject(
      BuildContext context, _RenderCentredOnText renderObject) {
    renderObject.middle = _middle(context);
  }
}

class _RenderCentredOnText extends RenderProxyBox {
  _RenderCentredOnText(this._middle);

  double _middle;
  set middle(double value) {
    if (value == _middle) return;
    _middle = value;
    markNeedsLayout();
  }

  // Kept from layout: a grandparent (the paragraph) asks for the baseline.
  double _height = 0;

  @override
  void performLayout() {
    super.performLayout();
    _height = size.height;
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      _height / 2 + _middle;

  @override
  double? computeDryBaseline(
          BoxConstraints constraints, TextBaseline baseline) =>
      getDryLayout(constraints).height / 2 + _middle;
}

/// [textSpans] with a [languageFlagSpan] before them, centred on the line of the first
/// styled run (a script-scaled word sets its own line height).
List<InlineSpan> withLeadingFlag(
  List<InlineSpan> textSpans, {
  required String languageCode,
  required double size,
  double gap = 6,
  TextStyle? fallbackStyle,
}) {
  return [
    languageFlagSpan(
      languageCode: languageCode,
      size: size,
      style: _firstStyle(textSpans) ?? fallbackStyle,
      gap: gap,
    ),
    ...textSpans,
  ];
}

TextStyle? _firstStyle(List<InlineSpan> spans) {
  for (final span in spans) {
    if (span is! TextSpan) continue;
    if (span.style != null) return span.style;
    final nested = _firstStyle(span.children ?? const []);
    if (nested != null) return nested;
  }
  return null;
}
