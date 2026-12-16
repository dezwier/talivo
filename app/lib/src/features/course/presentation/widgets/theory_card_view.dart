import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_style.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_example_audio_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_pulsing_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// What the pieces of a theory card's faces share ([TheoryFlipCard] lays them out): their keys and
/// the server's limits.
abstract final class TheoryCardFront {
  static const imageKey = 'theory-card-image';
  static const tableKey = 'theory-card-table';
  static const examplesKey = 'theory-card-examples';
  static const flipHintKey = 'theory-card-flip-hint';

  /// The server's card limits (`api/app/services/course_service/limits.py`): a table has at most
  /// 3 columns and 4 rows. More never reaches a card; if it did, the card stays card-sized.
  static const tableMaxColumns = 3;
  static const tableMaxRows = 4;
}

/// The title and the rule of a theory card; without [showTitle] (the hero holds it) the rule only.
class TheoryCardRule extends StatelessWidget {
  const TheoryCardRule({super.key, required this.content, this.showTitle = true});

  final TheoryContent content;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = showTitle && content.title.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title)
          QuestionText(
            content.title,
            textAlign: TextAlign.start,
            style: theme.textTheme.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w700, height: 1.25),
          ),
        if (title && content.rule.isNotEmpty) const SizedBox(height: 6),
        if (content.rule.isNotEmpty)
          QuestionText(
            content.rule,
            textAlign: TextAlign.start,
            style: theme.textTheme.bodyLarge?.copyWith(fontSize: 15.5, height: 1.45),
          ),
      ],
    );
  }
}

/// A theory card's photo ([url] as the API gives it), covering its box; it keeps its place while
/// it loads. [wrap] dresses it (also while it loads); [onError] takes its place when it fails,
/// else a quiet grey.
class TheoryCardImage extends StatelessWidget {
  const TheoryCardImage({super.key, required this.url, this.wrap, this.onError});

  final String url;
  final Widget Function(BuildContext context, Widget image)? wrap;
  final WidgetBuilder? onError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Image.network(
      ApiConfig.absoluteUrl(url),
      key: const ValueKey<String>(TheoryCardFront.imageKey),
      fit: BoxFit.cover,
      excludeFromSemantics: true,
      loadingBuilder: (context, child, progress) {
        final image = progress == null
            ? child
            : LearnPulsingPlaceholder(
                builder: (context, fill) => SizedBox.expand(child: ColoredBox(color: fill)),
              );
        return wrap?.call(context, image) ?? image;
      },
      errorBuilder: (context, error, stack) =>
          onError?.call(context) ?? ColoredBox(color: scheme.surfaceContainerHighest),
    );
  }
}

/// A band of a theory card's photo at [aspectRatio], full width.
class TheoryCardImageBand extends StatelessWidget {
  const TheoryCardImageBand({super.key, required this.url, this.aspectRatio = 4 / 3});

  final String url;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(aspectRatio: aspectRatio, child: TheoryCardImage(url: url));
  }
}

/// A theory card's table, at most [TheoryCardFront.tableMaxColumns] × [TheoryCardFront.tableMaxRows]:
/// a muted header, then rows between hairlines.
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
    final hairline = BorderSide(color: scheme.outlineVariant, width: 0.8);
    List<String> padded(List<String> cells) =>
        [...cells.take(columns), for (var i = cells.length; i < columns; i++) ''];
    Widget cell(String text, {bool head = false}) => Padding(
          padding: EdgeInsets.fromLTRB(2, head ? 4 : 8, 10, head ? 6 : 8),
          child: Text(
            // A table is the learned language's forms already: the backticks that mark them in
            // running text would only show as marks here.
            text.replaceAll('`', ''),
            style: head
                ? theme.textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w600)
                : theme.textTheme.bodyLarge?.copyWith(fontSize: 15.5),
          ),
        );
    final hasHeader = table.header.any((text) => text.isNotEmpty);
    return Table(
      key: const ValueKey<String>(TheoryCardFront.tableKey),
      border: TableBorder(horizontalInside: hairline, bottom: hairline),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        if (hasHeader) TableRow(children: [for (final text in padded(table.header)) cell(text, head: true)]),
        for (final row in rows) TableRow(children: [for (final text in padded(row)) cell(text)]),
      ],
    );
  }
}

/// The front's last line: the back holds the examples.
class TheoryCardFlipHint extends StatelessWidget {
  const TheoryCardFlipHint({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8);
    return Row(
      key: const ValueKey<String>(TheoryCardFront.flipHintKey),
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.flip_rounded, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            AppLocalizations.of(context)!.theoryCardFlipHint,
            style: theme.textTheme.labelMedium?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// A theory card's examples, each with its translation; with [audio] (the card's learning language
/// has TTS) each has a speaker that plays it ([TheoryExampleAudioButton], card [cardId]).
class TheoryCardExamples extends StatelessWidget {
  const TheoryCardExamples({super.key, required this.examples, this.cardId, this.audio = false});

  final List<TheoryExample> examples;
  final int? cardId;
  final bool audio;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cardId = this.cardId;
    final speaker = audio && cardId != null;
    return Column(
      key: const ValueKey<String>(TheoryCardFront.examplesKey),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, example) in examples.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(14, 12, speaker ? 6 : 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        QuestionText(
                          example.text,
                          textAlign: TextAlign.start,
                          style: theme.textTheme.bodyLarge
                              ?.copyWith(fontSize: 17, fontWeight: FontWeight.w700, height: 1.3),
                        ),
                        if (example.translation.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            example.translation,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontStyle: FontStyle.italic,
                              fontSize: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (speaker) ...[
                    const SizedBox(width: 4),
                    Transform.translate(
                      offset: const Offset(0, -4), // the icon's middle on the sentence's first line
                      child: TheoryExampleAudioButton(
                        key: TheoryExampleAudioButton.keyFor(i),
                        cardId: cardId,
                        index: i,
                        text: example.text,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
