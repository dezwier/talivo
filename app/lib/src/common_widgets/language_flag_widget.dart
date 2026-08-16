import 'package:flutter/material.dart';

/// Language codes that have a PNG asset in assets/languages/.
const Set<String> _codesWithAssets = {
  'en', 'us', 'es', 'xl', 'it', 'fr', 'de', 'jp', 'nl', 'nd', 'lt', 'pt', 'br', 'ar', 'eg', 'pd', 'sh', 'ma', 'ae', 'lv', 'ee', 'tr', 'hi',
  'no', 'sv', 'fi',
  'is', 'zh', 'th',
  'da', 'el',
  'pl', 'uk', 'ru', 'he',
  'ro',
  'ev', // Elvish (Sindarin) - One Ring image
  'eo',
  'ko', 'id', 'vi', 'bn', 'ur', 'fa', 'sw', 'te', 'mr', 'ta', 'tl', 'ms', 'gu', 'ca', 'cs', 'hu',
  'hk',
  'wu', 'pa', 'my', 'km', 'ne', 'af', 'si', 'hr', 'bg', 'sk', 'sl', 'sq',
  'am', 'ha', 'yo', 'ig', 'om', 'so', 'mg', 'zu', 'xh', 'ti',
  'jv', 'mn', 'sr', 'bs', 'ga',
  'kn', 'ml', 'or', 'lo', 'ps', 'sd', 'kk', 'uz', 'az', 'ku', 'mk', 'be', 'mt', 'gd', 'cy',
  'hy', 'ka', 'eu', 'tg', 'ky', 'tk', 'bo', 'ia', 'la',
  'sa', 'ag', 'on', 'mi', 'dt', 'hv',
  'pi', 'oe', 'wy', 'bh', 'cu',
};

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
    if (_codesWithAssets.contains(code)) {
      return _framedFlag(
        context,
        Image.asset(
          'assets/languages/$code.png',
          width: size,
          fit: BoxFit.contain,
        ),
      );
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
