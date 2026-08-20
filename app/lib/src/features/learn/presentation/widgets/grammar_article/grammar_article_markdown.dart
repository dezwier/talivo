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
        child is Table
            ? ClipRRect(
                borderRadius: BorderRadius.circular(_kArticleTableRadius),
                child: child,
              )
            : child,
    ];
    return super.build(context, wrapped);
  }
}
