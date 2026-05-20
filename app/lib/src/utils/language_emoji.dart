/// Maps language codes to their corresponding flag emojis
class LanguageEmoji {
  static const Map<String, String> emojiMap = {
    'en': '🇬🇧', // English (British)
    'us': '🇺🇸', // English (American)
    'es': '🇪🇸', // Spanish (Spain)
    'xl': '🌐', // MX+AR diagonal PNG (Latin America)
    'it': '🇮🇹', // Italian
    'fr': '🇫🇷', // French
    'de': '🇩🇪', // German
    'jp': '🇯🇵', // Japanese
    'nl': '🌐', // NL+BE diagonal PNG (Flemish)
    'nd': '🇳🇱', // Dutch (Netherlands)
    'lt': '🇱🇹', // Lithuanian
    'lv': '🇱🇻', // Latvian
    'ee': '🇪🇪', // Estonian (DB code ee)
    'pt': '🇵🇹', // Portuguese (Portugal)
    'br': '🇧🇷', // Portuguese (Brazil)
    'ar': '🌐', // Arabic (MSA) — neutral pan-Arab asset
    'eg': '🇪🇬',
    'pd': '🇵🇸',
    'sh': '🌐', // LB+SY diagonal PNG
    'ma': '🌐', // MA+DZ diagonal PNG
    'ae': '🇦🇪',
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
    'ru': '🇷🇺', // Russian
    'he': '🇮🇱', // Hebrew
    'ro': '🇷🇴', // Romanian
    'ev': '🧝', // Elvish (Sindarin)
    'eo': '⭐', // Esperanto (green star flag)
    'ko': '🇰🇷',
    'id': '🇮🇩',
    'vi': '🇻🇳',
    'bn': '🌐', // BD+IN diagonal PNG
    'ur': '🌐', // PK+IN diagonal PNG
    'fa': '🌐', // IR+TJ diagonal PNG
    'sw': '🌐', // TZ+KE diagonal PNG
    'te': '🇮🇳',
    'mr': '🇮🇳',
    'ta': '🌐', // IN+LK diagonal PNG
    'tl': '🇵🇭',
    'ms': '🌐', // MY+ID diagonal PNG
    'gu': '🇮🇳',
    'ca': '🏴', // Catalan (senyera in PNG asset)
    'cs': '🇨🇿',
    'hu': '🇭🇺',
    'hk': '🇭🇰', // Cantonese (DB code hk)
    'wu': '🇨🇳',
    'pa': '🌐', // IN+PK diagonal PNG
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
    'ha': '🌐', // NG+NE diagonal PNG
    'yo': '🇳🇬',
    'ig': '🇳🇬',
    'om': '🌐', // ET+KE diagonal PNG
    'so': '🇸🇴',
    'mg': '🇲🇬',
    'zu': '🇿🇦',
    'xh': '🇿🇦',
    'ti': '🌐', // ER+ET diagonal PNG
    'jv': '🇮🇩',
    'mn': '🇲🇳',
    'sr': '🇷🇸',
    'bs': '🇧🇦',
    'ga': '🇮🇪',
    'kn': '🇮🇳',
    'ml': '🇮🇳',
    'or': '🇮🇳',
    'lo': '🇱🇦',
    'ps': '🇦🇫',
    'sd': '🇵🇰',
    'kk': '🇰🇿',
    'uz': '🇺🇿',
    'az': '🇦🇿',
    'ku': '🌐', // TR+IQ diagonal PNG
    'mk': '🇲🇰',
    'be': '🇧🇾',
    'mt': '🇲🇹',
    'gd': '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
    'cy': '🏴󠁧󠁢󠁷󠁬󠁳󠁿',
    'hy': '🇦🇲',
    'ka': '🇬🇪',
    'eu': '🏴',
    'tg': '🇹🇯',
    'ky': '🇰🇬',
    'tk': '🇹🇲',
    'bo': '🏔️',
    'ia': '☀️',
    'la': '🏛️',
  };

  static String getEmoji(String languageCode) {
    return emojiMap[languageCode.toLowerCase()] ?? '🌐';
  }
}

