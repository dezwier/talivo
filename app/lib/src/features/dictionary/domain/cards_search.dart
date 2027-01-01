import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';

/// The [items] that have every word of [query] in their text, in either language and whatever the
/// case; all of them for an empty query.
List<PairedDictionaryItem> searchCards(List<PairedDictionaryItem> items, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();
  if (words.isEmpty) return items;
  return [
    for (final item in items)
      if (_textOf(item) case final text when words.every(text.contains)) item,
  ];
}

String _textOf(PairedDictionaryItem item) => item.cards.map((card) => card.translation).join('\n').toLowerCase();
