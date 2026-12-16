import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';

/// What the pieces of a theory card's front share ([TheoryFlipCard] lays them out): their keys and
/// the server's limits.
abstract final class TheoryCardFront {
  static const imageKey = 'theory-card-image';
  static const tableKey = 'theory-card-table';
  static const examplesKey = 'theory-card-examples';

  /// The photo is square; the card shows a band of it so the text fits below.
  static const imageAspect = 4 / 3;

  /// The server's card limits (`api/app/services/course_service/limits.py`): a table has at most
  /// 3 columns and 3 rows. More never reaches a card; if it did, the card stays card-sized.
  static const tableMaxColumns = 3;
  static const tableMaxRows = 3;
}

/// The title and the rule of a theory card.
class TheoryCardRule extends StatelessWidget {
  const TheoryCardRule({super.key, required this.content});

  final TheoryContent content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (content.title.isNotEmpty)
          QuestionText(
            content.title,
            textAlign: TextAlign.start,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        if (content.title.isNotEmpty && content.rule.isNotEmpty) const SizedBox(height: 6),
        if (content.rule.isNotEmpty)
          QuestionText(
            content.rule,
            textAlign: TextAlign.start,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
      ],
    );
  }
}

/// A band of a theory card's photo ([url] as the API gives it), full width; it keeps its place
/// while it loads and when it fails.
class TheoryCardImageBand extends StatelessWidget {
  const TheoryCardImageBand({super.key, required this.url, this.aspectRatio = TheoryCardFront.imageAspect});

  final String url;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AspectRatio(
      key: const ValueKey<String>(TheoryCardFront.imageKey),
      aspectRatio: aspectRatio,
      child: Image.network(
        ApiConfig.absoluteUrl(url),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return LearnPulsingPlaceholder(
            builder: (context, fill) => SizedBox.expand(child: ColoredBox(color: fill)),
          );
        },
        // A photo that does not load keeps its place, quietly.
        errorBuilder: (context, error, stack) => ColoredBox(color: scheme.surfaceContainerHighest),
      ),
    );
  }
}

/// A theory card's table, at most [TheoryCardFront.tableMaxColumns] × [TheoryCardFront.tableMaxRows].
class TheoryCardTable extends StatelessWidget {
  const TheoryCardTable({super.key, required this.table});

  final TheoryTable table;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rows = table.rows.take(TheoryCardFront.tableMaxRows).toList();
    final widest = [table.header.length, for (final row in rows) row.length].reduce((a, b) => a > b ? a : b);
    final columns = widest > TheoryCardFront.tableMaxColumns ? TheoryCardFront.tableMaxColumns : widest;
    if (columns == 0) return const SizedBox.shrink();
    List<String> padded(List<String> cells) =>
        [...cells.take(columns), for (var i = cells.length; i < columns; i++) ''];
    Widget cell(String text, {bool head = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(
            text,
            style: (head ? theme.textTheme.labelLarge : theme.textTheme.bodyMedium)?.copyWith(
              fontWeight: head ? FontWeight.w700 : null,
              color: head ? scheme.onPrimaryContainer : null,
            ),
          ),
        );
    return ClipRRect(
      key: const ValueKey<String>(TheoryCardFront.tableKey),
      borderRadius: BorderRadius.circular(10),
      child: Table(
        border: TableBorder.all(color: scheme.outlineVariant, borderRadius: BorderRadius.circular(10)),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          if (table.header.isNotEmpty)
            TableRow(
              decoration: BoxDecoration(color: scheme.primaryContainer.withValues(alpha: 0.7)),
              children: [for (final text in padded(table.header)) cell(text, head: true)],
            ),
          for (final row in rows) TableRow(children: [for (final text in padded(row)) cell(text)]),
        ],
      ),
    );
  }
}

/// A theory card's examples, each with its translation.
class TheoryCardExamples extends StatelessWidget {
  const TheoryCardExamples({super.key, required this.examples});

  final List<TheoryExample> examples;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      key: const ValueKey<String>(TheoryCardFront.examplesKey),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, example) in examples.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QuestionText(
                    example.text,
                    textAlign: TextAlign.start,
                    style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (example.translation.isNotEmpty)
                    Text(
                      example.translation,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
