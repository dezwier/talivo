/// Maps language codes to their corresponding flag emojis
class LanguageEmoji {
  static const Map<String, String> emojiMap = {
    'en': '🇬🇧', // English - UK flag
    'es': '🇪🇸', // Spanish
    'it': '🇮🇹', // Italian
    'fr': '🇫🇷', // French
    'de': '🇩🇪', // German
    'jp': '🇯🇵', // Japanese
    'nl': '🇳🇱', // Dutch (Flemish)
    'lt': '🇱🇹', // Lithuanian
    'lv': '🇱🇻', // Latvian
    'ee': '🇪🇪', // Estonian (DB code ee)
    'pt': '🇵🇹', // Portuguese
    'ar': '🇸🇦', // Arabic - Saudi Arabian flag
    'tr': '🇹🇷', // Turkish
    'hi': '🇮🇳', // Hindi
    'no': '🇳🇴', // Norwegian
    'sv': '🇸🇪', // Swedish
    'fi': '🇫🇮', // Finnish
    'is': '🇮🇸', // Icelandic
    'zh': '🇨🇳', // Mandarin Chinese
    'th': '🇹🇭', // Thai
    'da': '🇩🇰', // Danish
    'el': '🇬🇷', // Greek
    'pl': '🇵🇱', // Polish
    'uk': '🇺🇦', // Ukrainian
    'ro': '🇷🇴', // Romanian
    'ev': '🧝', // Elvish (Sindarin)
    'eo': '⭐', // Esperanto (green star flag)
    'ko': '🇰🇷',
    'id': '🇮🇩',
    'vi': '🇻🇳',
    'bn': '🇧🇩',
    'ur': '🇵🇰',
    'fa': '🇮🇷',
    'sw': '🇰🇪',
    'te': '🇮🇳',
    'mr': '🇮🇳',
    'ta': '🇮🇳',
    'tl': '🇵🇭',
    'ms': '🇲🇾',
    'gu': '🇮🇳',
    'ca': '🏴', // Catalan (senyera in PNG asset)
    'cs': '🇨🇿',
    'hu': '🇭🇺',
    'hk': '🇭🇰', // Cantonese (DB code hk)
    'wu': '🇨🇳',
    'pa': '🇮🇳',
    'my': '🇲🇲',
    'km': '🇰🇭',
    'ne': '🇳🇵',
    'af': '🇿🇦',
    'si': '🇱🇰',
    'hr': '🇭🇷',
    'bg': '🇧🇬',
    'sk': '🇸🇰',
    'sl': '🇸🇮',
    'sq': '🇦🇱',
    'am': '🇪🇹',
    'ha': '🇳🇬',
    'yo': '🇳🇬',
    'ig': '🇳🇬',
    'om': '🇪🇹',
    'so': '🇸🇴',
    'mg': '🇲🇬',
    'zu': '🇿🇦',
    'xh': '🇿🇦',
    'ti': '🇪🇹',
  };

  static String getEmoji(String languageCode) {
    return emojiMap[languageCode.toLowerCase()] ?? '🌐';
  }
}

