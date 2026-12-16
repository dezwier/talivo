import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

const double _kArticleTableRadius = 12;
const String kGrammarArticleCodeBadgeKeyPrefix = 'grammar-article-code-badge';

MarkdownStyleSheet _grammarArticleMarkdownStyleSheet(
  ThemeData theme, {
  bool lead = false,
}) {
  final tableBorderColor = theme.colorScheme.outlineVariant;
  return MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: lead
        ? theme.textTheme.bodyLarge?.copyWith(height: 1.6)
        : theme.textTheme.bodyMedium?.copyWith(height: 1.7),
    pPadding: const EdgeInsets.only(bottom: 4),
    blockSpacing: 14,
    tableHead: theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w800,
      color: theme.colorScheme.onPrimaryContainer,
    ),
    tableCellsDecoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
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
    this.lead = false,
  });

  final String data;
  final bool selectable;

  /// A lesson's opening paragraph: a size up from body text.
  final bool lead;

  /// When set, render compact inline markdown in this style (quiz prompts).
  final TextStyle? style;

  /// Center inline quiz text (prompt, choices, explanation).
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var styleSheet = style == null
        ? _grammarArticleMarkdownStyleSheet(theme, lead: lead)
        : _grammarInlineMarkdownStyleSheet(theme, style!);
    if (centered) {
      styleSheet = styleSheet.copyWith(textAlign: WrapAlignment.center);
    }
    return _RoundedTableMarkdownBody(
      data: data,
      selectable: selectable,
      styleSheet: styleSheet,
      inlineSyntaxes: [_GrammarExampleGlossSyntax()],
      builders: <String, MarkdownElementBuilder>{
        'code': _GrammarInlineCodeBuilder(),
        _kGlossTag: _GrammarGlossBuilder(),
      },
    );
  }
}

const String _kGlossTag = 'gloss';

/// An example badge with its meaning after it, `` `la casa` (the house) ``:
/// the meaning is set apart in a muted italic so the example stands out.
class _GrammarExampleGlossSyntax extends md.InlineSyntax {
  _GrammarExampleGlossSyntax()
      : super(r'`([^`\n]+)`[ \t]*\(([^()\n]{1,160})\)', startCharacter: 0x60);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('code', match.group(1)!));
    parser.addNode(md.Text(' '));
    parser.addNode(md.Element.text(_kGlossTag, '(${match.group(2)!.trim()})'));
    return true;
  }
}

class _GrammarGlossBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final base = parentStyle ?? DefaultTextStyle.of(context).style;
    return Text.rich(
      TextSpan(
        text: element.textContent,
        style: base.copyWith(
          fontStyle: FontStyle.italic,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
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
    final base = style ?? DefaultTextStyle.of(context).style;
    return DecoratedBox(
      key: ValueKey<String>('$kGrammarArticleCodeBadgeKeyPrefix:$text'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          text,
          style: base.copyWith(
            fontFamily: null,
            fontWeight: FontWeight.w500,
            height: 1.15,
            backgroundColor: Colors.transparent,
            color: base.color ?? scheme.onSurface,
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
    super.inlineSyntaxes,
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
              children: [
                for (var i = 0; i < table.children.length; i++)
                  i == 0
                      ? TableRow(
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primaryContainer
                                .withValues(alpha: 0.7),
                          ),
                          children: table.children[i].children,
                        )
                      : table.children[i],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
