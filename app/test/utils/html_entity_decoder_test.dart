import 'package:archipelago/src/utils/html_entity_decoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('decodes curly quote entities', () {
    expect(
      HtmlEntityDecoder.decode('&lsquo;a&rsquo; &ldquo;b&rdquo;'),
      '‘a’ “b”',
    );
  });

  test('decodes &amp; once, last', () {
    expect(HtmlEntityDecoder.decode('a &amp; b'), 'a & b');
    expect(HtmlEntityDecoder.decode('&amp;lt;'), '&lt;');
  });

  test('numeric entities, and invalid ones left as they are', () {
    expect(HtmlEntityDecoder.decode('it&#39;s &#x27;x&#x27;'), "it's 'x'");
    expect(HtmlEntityDecoder.decode('&#x110000;'), '&#x110000;');
    expect(HtmlEntityDecoder.decode('&#99999999999999999999;'), '&#99999999999999999999;');
  });
}
