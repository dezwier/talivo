import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

const double _kArticleTableRadius = 12;

MarkdownStyleSheet _grammarArticleMarkdownStyleSheet(ThemeData theme) {
  final tableBorderColor = theme.colorScheme.outlineVariant;
  return MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: theme.textTheme.bodyMedium?.copyWith(
      height: 1.7,
    ),
    a: theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.primary,
    ),
    h1: theme.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
    ),
    h2: theme.textTheme.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
    ),
    h3: theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w800,
    ),
    h1Padding: const EdgeInsets.only(top: 16),
    h2Padding: const EdgeInsets.only(top: 16),
    h3Padding: const EdgeInsets.only(top: 12),
    h4Padding: const EdgeInsets.only(top: 12),
    h5Padding: const EdgeInsets.only(top: 12),
    h6Padding: const EdgeInsets.only(top: 12),
    tableBorder: TableBorder.all(
      color: tableBorderColor,
      borderRadius: BorderRadius.circular(_kArticleTableRadius),
    ),
  );
}

class GrammarArticleMarkdownBody extends StatelessWidget {
  const GrammarArticleMarkdownBody({
    super.key,
    required this.data,
    this.selectable = true,
  });

  final String data;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    return _RoundedTableMarkdownBody(
      data: data,
      selectable: selectable,
      styleSheet: _grammarArticleMarkdownStyleSheet(Theme.of(context)),
    );
  }
}

class _RoundedTableMarkdownBody extends MarkdownBody {
  const _RoundedTableMarkdownBody({
    required super.data,
    required super.selectable,
    required super.styleSheet,
  });

  @override
  Widget build(BuildContext context, List<Widget>? children) {
    final wrapped = [
      for (final child in children ?? const <Widget>[])
        child is Table ? _ScrollableArticleTable(table: child) : child,
    ];
    return super.build(context, wrapped);
  }
}

class _ScrollableArticleTable extends StatefulWidget {
  const _ScrollableArticleTable({required this.table});

  final Table table;

  @override
  State<_ScrollableArticleTable> createState() => _ScrollableArticleTableState();
}

class _ScrollableArticleTableState extends State<_ScrollableArticleTable> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final table = widget.table;
    return MediaQuery.removePadding(
      context: context,
      removeTop: true,
      removeBottom: true,
      removeLeft: true,
      removeRight: true,
      child: Scrollbar(
        controller: _controller,
        child: SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          primary: false,
          padding: const EdgeInsets.only(bottom: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_kArticleTableRadius),
            child: Table(
              defaultColumnWidth: const IntrinsicColumnWidth(),
              defaultVerticalAlignment: table.defaultVerticalAlignment,
              columnWidths: table.columnWidths,
              border: table.border,
              textBaseline: table.textBaseline,
              textDirection: table.textDirection,
              children: table.children,
            ),
          ),
        ),
      ),
    );
  }
}
