part of 'grammar_article_quiz_page.dart';

class _CloseBody extends StatelessWidget {
  const _CloseBody({
    required this.sentence,
    required this.correctAnswer,
    required this.controller,
    required this.focusNode,
    required this.solved,
    required this.wrong,
    required this.onSubmitted,
    required this.onHint,
    required this.onReveal,
  });

  static const _blank = '___';

  final String sentence;
  final String correctAnswer;
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool solved;
  final bool wrong;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onHint;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.titleMedium;
    final blankAt = sentence.indexOf(_blank);
    final before = blankAt < 0 ? sentence : sentence.substring(0, blankAt);
    final after =
        blankAt < 0 ? '' : sentence.substring(blankAt + _blank.length);
    final fill = wrong
        ? _quizWrongFill(scheme)
        : solved
            ? _quizCorrectFill(scheme)
            : scheme.surfaceContainerHighest;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: fill,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Column(
              children: [
                ListenableBuilder(
                  listenable: Listenable.merge([controller, focusNode]),
                  builder: (context, _) {
                    return Text.rich(
                      TextSpan(
                        style: style,
                        children: [
                          if (before.trim().isNotEmpty)
                            TextSpan(text: '${before.trim()} '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.baseline,
                            baseline: TextBaseline.alphabetic,
                            child: _CloseBlankVisual(
                              text: solved
                                  ? correctAnswer
                                  : controller.text,
                              style: style,
                              correctAnswer: correctAnswer,
                              underline: wrong
                                  ? Colors.red
                                  : focusNode.hasFocus
                                      ? scheme.primary
                                      : scheme.outline,
                              onTap: solved
                                  ? null
                                  : () => focusNode.requestFocus(),
                            ),
                          ),
                          if (after.trim().isNotEmpty)
                            TextSpan(text: ' ${after.trim()}'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      strutStyle: style == null
                          ? null
                          : StrutStyle.fromTextStyle(
                              style,
                              forceStrutHeight: true,
                            ),
                    );
                  },
                ),
                IgnorePointer(
                  child: Opacity(
                    opacity: 0,
                    child: SizedBox(
                      width: 1,
                      height: 1,
                      child: TextField(
                        key: const ValueKey<String>(
                          'grammar-article-quiz-close-input',
                        ),
                        controller: controller,
                        focusNode: focusNode,
                        enabled: !solved,
                        autofocus: !solved,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableInteractiveSelection: false,
                        textInputAction: TextInputAction.done,
                        onSubmitted: onSubmitted,
                        scrollPadding: const EdgeInsets.fromLTRB(
                          20,
                          20,
                          20,
                          180,
                        ),
                        decoration: const InputDecoration.collapsed(
                          hintText: '',
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!solved) ...[
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              return _CloseActionButtons(
                canSubmit: controller.text.trim().isNotEmpty,
                revealLabel: l10n.grammarArticleQuizCloseReveal,
                hintLabel: l10n.grammarArticleQuizCloseHint,
                enterLabel: l10n.grammarArticleQuizCloseEnter,
                onReveal: onReveal,
                onHint: onHint,
                onEnter: () => onSubmitted(controller.text),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _CloseBlankVisual extends StatelessWidget {
  const _CloseBlankVisual({
    required this.text,
    required this.style,
    required this.correctAnswer,
    required this.underline,
    required this.onTap,
  });

  final String text;
  final TextStyle? style;
  final String correctAnswer;
  final Color underline;
  final VoidCallback? onTap;

  int get _blankLength =>
      max(normalizeClozeText(correctAnswer).characters.length, 3);

  double _minWidth(BuildContext context) {
    final measureStyle = style ?? DefaultTextStyle.of(context).style;
    final painter = TextPainter(
      text: TextSpan(text: '_' * _blankLength, style: measureStyle),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.size.width;
  }

  @override
  Widget build(BuildContext context) {
    final empty = text.isEmpty;
    return GestureDetector(
      key: const ValueKey<String>('grammar-article-quiz-close-blank'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: _minWidth(context),
          maxWidth: 220,
        ),
        child: Text(
          empty ? '_' * _blankLength : text,
          maxLines: 1,
          textAlign: TextAlign.center,
          strutStyle: style == null
              ? null
              : StrutStyle.fromTextStyle(style!, forceStrutHeight: true),
          style: empty
              ? (style ?? DefaultTextStyle.of(context).style).copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.38),
                )
              : (style ?? DefaultTextStyle.of(context).style).copyWith(
                  decoration: TextDecoration.underline,
                  decorationColor: underline,
                  decorationThickness: 1.4,
                ),
        ),
      ),
    );
  }
}

class _CloseActionButtons extends StatelessWidget {
  const _CloseActionButtons({
    required this.canSubmit,
    required this.revealLabel,
    required this.hintLabel,
    required this.enterLabel,
    required this.onReveal,
    required this.onHint,
    required this.onEnter,
  });

  final bool canSubmit;
  final String revealLabel;
  final String hintLabel;
  final String enterLabel;
  final VoidCallback onReveal;
  final VoidCallback onHint;
  final VoidCallback onEnter;

  ButtonStyle _tonalStyle(BuildContext context, {required Color iconColor}) {
    final colorScheme = Theme.of(context).colorScheme;
    return FilledButton.styleFrom(
      backgroundColor: colorScheme.surfaceContainerHigh,
      foregroundColor: colorScheme.onSurfaceVariant,
      iconColor: iconColor,
      visualDensity: VisualDensity.standard,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      minimumSize: const Size(0, 48),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final revealIconColor = colorScheme.secondary.withValues(alpha: 0.82);
    const hintIconColor = Color(0xFFAE8E2D);

    return Row(
      children: [
        Expanded(
          child: FilledButton.tonalIcon(
            key: const ValueKey<String>('grammar-article-quiz-close-reveal'),
            onPressed: onReveal,
            style: _tonalStyle(context, iconColor: revealIconColor),
            icon: const Icon(Icons.visibility_outlined),
            label: Text(revealLabel),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.tonalIcon(
            key: const ValueKey<String>('grammar-article-quiz-close-hint'),
            onPressed: onHint,
            style: _tonalStyle(context, iconColor: hintIconColor),
            icon: const Icon(Icons.lightbulb_outline),
            label: Text(hintLabel),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.icon(
            key: const ValueKey<String>('grammar-article-quiz-close-submit'),
            onPressed: canSubmit ? onEnter : null,
            style: exerciseEnterButtonStyle(context).copyWith(
              visualDensity: VisualDensity.standard,
              minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            ),
            icon: const Icon(Icons.keyboard_return),
            label: Text(enterLabel),
          ),
        ),
      ],
    );
  }
}
