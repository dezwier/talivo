/// Split a grammar-article markdown blob into intro preamble + chapter bodies.
class GrammarArticleChapterSplit {
  const GrammarArticleChapterSplit({
    required this.preamble,
    required this.chapters,
  });

  /// Markdown before the first subtitle heading (shown on the intro page).
  final String preamble;

  /// One markdown string per heading section, including the heading line.
  final List<String> chapters;
}

final _atxHeading = RegExp(
  r'^ {0,3}(#{1,3})[ \t]+(.+?)[ \t]*#*[ \t]*$',
);

/// Split [markdown] on ATX headings (`#`–`###`).
///
/// Text before the first heading is [GrammarArticleChapterSplit.preamble].
/// A leading H1 whose text matches [articleTitle] is not treated as a chapter.
/// With no headings, the whole body is a single chapter and preamble is empty.
GrammarArticleChapterSplit splitGrammarArticleChapters(
  String markdown, {
  String? articleTitle,
}) {
  final text = markdown.replaceAll('\r\n', '\n');
  if (text.trim().isEmpty) {
    return const GrammarArticleChapterSplit(preamble: '', chapters: []);
  }

  final lines = text.split('\n');
  final headingIndexes = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (_atxHeading.hasMatch(lines[i])) {
      headingIndexes.add(i);
    }
  }

  if (headingIndexes.isEmpty) {
    return GrammarArticleChapterSplit(preamble: '', chapters: [text.trim()]);
  }

  var indexes = List<int>.from(headingIndexes);
  final title = (articleTitle ?? '').trim();
  if (title.isNotEmpty) {
    final firstMatch = _atxHeading.firstMatch(lines[indexes.first]);
    if (firstMatch != null &&
        firstMatch.group(1)!.length == 1 &&
        firstMatch.group(2)!.trim().toLowerCase() == title.toLowerCase()) {
      indexes = indexes.sublist(1);
    }
  }

  if (indexes.isEmpty) {
    final droppedFirst = headingIndexes.first;
    final before = lines.sublist(0, droppedFirst).join('\n').trim();
    final after = droppedFirst + 1 < lines.length
        ? lines.sublist(droppedFirst + 1).join('\n').trim()
        : '';
    if (after.isEmpty) {
      return GrammarArticleChapterSplit(
        preamble: before,
        chapters: const [],
      );
    }
    return GrammarArticleChapterSplit(
      preamble: before,
      chapters: [after],
    );
  }

  final firstChapterLine = indexes.first;
  final preamble = lines.sublist(0, firstChapterLine).join('\n').trim();
  // If a duplicate H1 was skipped, drop that heading line from the preamble.
  final cleanedPreamble = _stripDuplicateTitleHeading(
    preamble,
    articleTitle: title,
  );

  final chapters = <String>[];
  for (var i = 0; i < indexes.length; i++) {
    final start = indexes[i];
    final end = i + 1 < indexes.length ? indexes[i + 1] : lines.length;
    final chunk = lines.sublist(start, end).join('\n').trim();
    if (chunk.isNotEmpty) {
      chapters.add(chunk);
    }
  }

  return GrammarArticleChapterSplit(
    preamble: cleanedPreamble,
    chapters: chapters,
  );
}

String _stripDuplicateTitleHeading(String preamble, {required String articleTitle}) {
  if (preamble.isEmpty || articleTitle.isEmpty) return preamble;
  final lines = preamble.split('\n');
  final kept = <String>[];
  for (final line in lines) {
    final match = _atxHeading.firstMatch(line);
    if (match != null &&
        match.group(1)!.length == 1 &&
        match.group(2)!.trim().toLowerCase() == articleTitle.toLowerCase()) {
      continue;
    }
    kept.add(line);
  }
  return kept.join('\n').trim();
}
