/// Utility class for decoding HTML entities in text
class HtmlEntityDecoder {
  /// Decodes common HTML entities in a string
  /// Handles entities like &amp;, &quot;, &apos;, &lsquo;, &rsquo;, &l39;, etc.
  static String decode(String text) {
    if (text.isEmpty) return text;
    
    // Common HTML entities mapping (case-insensitive)
    // '&amp;' is decoded last (below), so '&amp;lt;' stays '&lt;'.
    final Map<String, String> entities = {
      '&lt;': '<',
      '&gt;': '>',
      '&quot;': '"',
      '&apos;': "'",
      '&nbsp;': ' ',
      '&lsquo;': '\u2018',
      '&rsquo;': '\u2019',
      '&ldquo;': '\u201C',
      '&rdquo;': '\u201D',
      '&ndash;': '–',
      '&mdash;': '—',
      '&hellip;': '…',
      '&l39;': "'", // Common typo/variant
      '&r39;': "'", // Common typo/variant
      '&L39;': "'", // Uppercase variant
      '&R39;': "'", // Uppercase variant
    };
    
    String result = text;
    
    // Replace named entities
    entities.forEach((entity, replacement) {
      result = result.replaceAll(entity, replacement);
    });
    
    // Handle numeric entities like &#39; or &#x27;
    result = result.replaceAllMapped(
      RegExp(r'&#(\d+);'),
      (match) => _charFromCode(int.tryParse(match.group(1)!), match.group(0)!),
    );
    
    // Handle hex entities like &#x27;
    result = result.replaceAllMapped(
      RegExp(r'&#x([0-9a-fA-F]+);'),
      (match) => _charFromCode(int.tryParse(match.group(1)!, radix: 16), match.group(0)!),
    );

    return result.replaceAll('&amp;', '&');
  }

  /// The character for a numeric entity, or the entity unchanged when the code is not a valid code point.
  static String _charFromCode(int? code, String original) {
    if (code == null || code < 0 || code > 0x10FFFF) return original;
    return String.fromCharCode(code);
  }
}

