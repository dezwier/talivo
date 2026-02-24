import 'package:flutter/material.dart';
import 'package:archipelago/src/utils/language_emoji.dart';

/// Language codes that have a PNG asset in assets/languages/.
const Set<String> _codesWithAssets = {
  'en', 'es', 'it', 'fr', 'de', 'jp', 'nl', 'lt', 'pt', 'ar', 'lv', 'ee', 'tr', 'hi',
  'no', 'sv', 'fi',
  'is', 'zh', 'th',
  'da', 'el',
  'pl', 'uk',
  'ro',
  'ev', // Elvish (Sindarin) - One Ring image
};

/// Shows a language flag as an image when available, otherwise the emoji fallback.
class LanguageFlagWidget extends StatelessWidget {
  final String languageCode;
  final double size;

  const LanguageFlagWidget({
    super.key,
    required this.languageCode,
    this.size = 20,
  });

  @override
  Widget build(BuildContext context) {
    final code = languageCode.toLowerCase();
    if (_codesWithAssets.contains(code)) {
      final radius = size * 0.12;
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Image.asset(
          'assets/languages/$code.png',
          width: size,
          fit: BoxFit.contain,
        ),
      );
    }
    return Text(
      LanguageEmoji.getEmoji(languageCode),
      style: TextStyle(fontSize: size, height: 1.0),
    );
  }
}
