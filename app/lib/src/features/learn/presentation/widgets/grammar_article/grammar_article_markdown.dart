import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

const double _kArticleTableRadius = 12;
const String kGrammarArticleCodeBadgeKeyPrefix = 'grammar-article-code-badge';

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
    code: theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
      backgroundColor: Colors.transparent,
    ),
  );
}

MarkdownStyleSheet _grammarInlineMarkdownStyleSheet(
  ThemeData theme,
  TextStyle style,
) {
  return MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: style,
    pPadding: EdgeInsets.zero,
    blockSpacing: 0,
    em: style.copyWith(fontStyle: FontStyle.italic),
    strong: style.copyWith(fontWeight: FontWeight.w700),
    del: style.copyWith(decoration: TextDecoration.lineThrough),
    code: style.copyWith(
      fontWeight: FontWeight.w600,
      backgroundColor: Colors.transparent,
    ),
    a: style.copyWith(color: theme.colorScheme.primary),
    listBullet: style,
    h1: style.copyWith(fontWeight: FontWeight.w800),
    h2: style.copyWith(fontWeight: FontWeight.w800),
    h3: style.copyWith(fontWeight: FontWeight.w800),
    h4: style.copyWith(fontWeight: FontWeight.w700),
    h5: style.copyWith(fontWeight: FontWeight.w700),
    h6: style.copyWith(fontWeight: FontWeight.w700),
    h1Padding: EdgeInsets.zero,
    h2Padding: EdgeInsets.zero,
    h3Padding: EdgeInsets.zero,
    h4Padding: EdgeInsets.zero,
    h5Padding: EdgeInsets.zero,
    h6Padding: EdgeInsets.zero,
  );
}

class GrammarArticleMarkdownBody extends StatelessWidget {
  const GrammarArticleMarkdownBody({
    super.key,
    required this.data,
    this.selectable = true,
    this.style,
    this.centered = false,
  });

  final String data;
  final bool selectable;

  /// When set, render compact inline markdown in this style (quiz prompts).
  final TextStyle? style;

  /// Center inline quiz text (prompt, choices, explanation).
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var styleSheet = style == null
        ? _grammarArticleMarkdownStyleSheet(theme)
        : _grammarInlineMarkdownStyleSheet(theme, style!);
    if (centered) {
      styleSheet = styleSheet.copyWith(textAlign: WrapAlignment.center);
    }
    return _RoundedTableMarkdownBody(
      data: data,
      selectable: selectable,
      styleSheet: styleSheet,
      builders: <String, MarkdownElementBuilder>{
        'code': _GrammarInlineCodeBuilder(),
      },
    );
  }
}

class _GrammarInlineCodeBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final text = element.textContent;
    if (text.isEmpty || text.contains('\n')) return null;
    return Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _GrammarInlineCodeBadge(
              text: text,
              style: parentStyle ?? preferredStyle,
            ),
          ),
        ],
      ),
    );
  }
}

class _GrammarInlineCodeBadge extends StatelessWidget {
  const _GrammarInlineCodeBadge({required this.text, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fill = Color.alphaBlend(
      scheme.primary.withValues(alpha: 0.12),
      scheme.surfaceContainerHighest,
    );
    return DecoratedBox(
      key: ValueKey<String>('$kGrammarArticleCodeBadgeKeyPrefix:$text'),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        child: Text(
          text,
          style: (style ?? DefaultTextStyle.of(context).style).copyWith(
            fontFamily: null,
            fontWeight: FontWeight.w600,
            height: 1.15,
            backgroundColor: Colors.transparent,
            color: scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _RoundedTableMarkdownBody extends MarkdownBody {
  const _RoundedTableMarkdownBody({
    required super.data,
    required super.selectable,
    required super.styleSheet,
    super.builders,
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
  State<_ScrollableArticleTable> createState() =>
      _ScrollableArticleTableState();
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
