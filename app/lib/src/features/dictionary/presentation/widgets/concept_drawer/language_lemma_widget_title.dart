part of 'language_lemma_widget.dart';

/// Private title-building helpers for [LanguageLemmaWidgetState].
///
/// Kept as a `part` so the State class stays small and readable while preserving
/// access to its private members.
extension LanguageLemmaWidgetTitle on LanguageLemmaWidgetState {
  void showCopiedBadgeAt(BuildContext context, Offset globalPosition) {
    final overlay = Overlay.of(context);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return Positioned(
          left: globalPosition.dx - 48,
          top: globalPosition.dy - 40,
          child: Material(
            color: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: theme.colorScheme.inverseSurface,
                borderRadius: BorderRadius.circular(6),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Text(
                AppLocalizations.of(context)!.commonCopiedToClipboard,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onInverseSurface,
                  fontSize: 11,
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(entry);
    Future.delayed(const Duration(milliseconds: 800), () {
      entry.remove();
    });
  }

  TextStyle getTitleTextStyle(BuildContext context) {
    final titleLarge = Theme.of(context).textTheme.titleLarge;
    final baseSize =
        AppTypography.scaleFontSize((titleLarge?.fontSize ?? 22) * 0.95);
    final isWordLemma = widget.card.id != 0 && widget.card.entryKind == 'word';
    final phraseSize =
        isWordLemma ? baseSize * widget.wordTitleScale : baseSize * 1.00;
    final baseStyle = titleLarge?.copyWith(
      fontSize: phraseSize,
    );
    return baseStyle?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        ) ??
        TextStyle(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurface,
          fontFamily: 'tt_ramilas',
        );
  }

  TextStyle? getPlaceholderTitleStyle(BuildContext context) {
    return Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w400,
          fontStyle: FontStyle.italic,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        );
  }

  /// One entry per visible script row; `scriptName`/`scriptCode` empty when unknown
  /// or when title overrides disable DB-level sizing.
  List<
      ({
        String text,
        String scriptName,
        String scriptCode,
        double? learningFontSize,
      })> lemmaTitleDbRows({
    required bool isPlaceholder,
    required bool useFullCardScriptRowsForTitle,
    required List<DictionaryCardScriptText> displayScriptTexts,
    required List<DictionaryCardScriptText> metaScriptTexts,
    required String displayPrimaryText,
    required List<String> displaySecondaryScriptTexts,
  }) {
    ({
      String scriptName,
      String scriptCode,
      double? learningFontSize,
    }) metaForSecondaryIndex(int secondaryIndex) {
      if (metaScriptTexts.isEmpty) {
        return (scriptName: '', scriptCode: '', learningFontSize: null);
      }
      final row = secondaryIndex + 1 < metaScriptTexts.length
          ? metaScriptTexts[secondaryIndex + 1]
          : metaScriptTexts.first;
      return (
        scriptName: row.scriptName.trim(),
        scriptCode: row.scriptCode.trim(),
        learningFontSize: row.learningFontSize,
      );
    }

    if (!useFullCardScriptRowsForTitle || displayScriptTexts.isEmpty) {
      final out = <({
        String text,
        String scriptName,
        String scriptCode,
        double? learningFontSize,
      })>[];
      if (metaScriptTexts.isEmpty) {
        out.add((
          text: displayPrimaryText,
          scriptName: '',
          scriptCode: '',
          learningFontSize: null,
        ));
      } else {
        final m0 = metaScriptTexts.first;
        out.add((
          text: displayPrimaryText,
          scriptName: m0.scriptName.trim(),
          scriptCode: m0.scriptCode.trim(),
          learningFontSize: m0.learningFontSize,
        ));
      }
      var i = 0;
      for (final s in displaySecondaryScriptTexts) {
        final m = metaForSecondaryIndex(i);
        out.add((
          text: s,
          scriptName: m.scriptName,
          scriptCode: m.scriptCode,
          learningFontSize: m.learningFontSize,
        ));
        i++;
      }
      return out;
    }
    final primaryRaw =
        HtmlEntityDecoder.decode(displayScriptTexts.first.text.trim());
    final pDisplay =
        isPlaceholder ? primaryRaw : dictionaryLemmaSentenceCase(primaryRaw);
    final rows = <({
      String text,
      String scriptName,
      String scriptCode,
      double? learningFontSize,
    })>[
      (
        text: pDisplay,
        scriptName: displayScriptTexts.first.scriptName,
        scriptCode: displayScriptTexts.first.scriptCode,
        learningFontSize: displayScriptTexts.first.learningFontSize,
      ),
    ];
    for (final row in displayScriptTexts.skip(1)) {
      final dec = HtmlEntityDecoder.decode(row.text.trim());
      if (dec.isEmpty || dec == primaryRaw.trim()) continue;
      final d = isPlaceholder ? dec : dictionaryLemmaSentenceCase(dec);
      rows.add((
        text: d,
        scriptName: row.scriptName,
        scriptCode: row.scriptCode,
        learningFontSize: row.learningFontSize,
      ));
    }
    return rows;
  }

  LearningFontSizingContext? learningFontSizingContext(
    BuildContext context, {
    required bool enableForLearningLemma,
  }) {
    if (!enableForLearningLemma) return null;
    final learn = widget.targetLanguageCodeForScriptFilter?.trim();
    if (learn == null || learn.isEmpty) return null;
    final native = widget.nativeLanguageCodeForScriptSizing ??
        context.read<AuthProvider?>()?.currentUser?.langNative;
    return learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: learn,
      sessionNativeLanguageCode: native,
    );
  }

  List<InlineSpan> buildLemmaTitleRichChildren(
    BuildContext context, {
    required bool isPlaceholder,
    required TextStyle? displayTitleStyle,
    required bool applyLearningDbFontSizingToTitle,
    required bool useFullCardScriptRowsForTitle,
    required LearningFontSizingContext? learningFontSizingContext,
    required List<DictionaryCardScriptText> displayScriptTexts,
    required List<DictionaryCardScriptText> metaScriptTexts,
    required String displayPrimaryText,
    required List<String> displaySecondaryScriptTexts,
    required bool isPhraseOrSentence,
    required bool forceSecondaryInline,
    required bool forceSecondaryOnNewLine,
    required Color? titlePrimaryColor,
    required Color? titleSecondaryColor,
  }) {
    final useTengwar =
        widget.languageCode.toLowerCase() == 'ev' && !isPlaceholder;
    final baseTitleStyle = getTitleTextStyle(context);
    final syncedFlagSize =
        ((displayTitleStyle ?? baseTitleStyle).fontSize ?? 22) * 1;
    final dotStyle = displayTitleStyle?.copyWith(
          fontSize: baseTitleStyle.fontSize,
          color:
              Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.36),
        ) ??
        baseTitleStyle;
    final rows = lemmaTitleDbRows(
      isPlaceholder: isPlaceholder,
      useFullCardScriptRowsForTitle: useFullCardScriptRowsForTitle,
      displayScriptTexts: displayScriptTexts,
      metaScriptTexts: metaScriptTexts,
      displayPrimaryText: displayPrimaryText,
      displaySecondaryScriptTexts: displaySecondaryScriptTexts,
    );
    final children = <InlineSpan>[
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.only(right: 8.0),
          child: Transform.translate(
            offset: const Offset(0, -3),
            child: LanguageFlagWidget(
              languageCode: widget.languageCode,
              size: syncedFlagSize.clamp(16.0, 34.0),
            ),
          ),
        ),
      ),
    ];
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (i > 0) {
        if (!isPhraseOrSentence || forceSecondaryInline) {
          if (!forceSecondaryOnNewLine) {
            children.add(TextSpan(text: '  ·  ', style: dotStyle));
          }
        }
        if ((isPhraseOrSentence && !forceSecondaryInline) ||
            forceSecondaryOnNewLine) {
          children.add(const TextSpan(text: '\n'));
        }
      }
      final rawText = row.text;
      final showText = useTengwar ? transcribeToTengwar(rawText) : rawText;
      final secondaryIndex = i - 1;
      final Color? rowColor = i == 0
          ? titlePrimaryColor
          : titleSecondaryColor ??
              Theme.of(context).colorScheme.onSurface.withValues(
                    alpha: (0.58 - (secondaryIndex * 0.10)).clamp(0.28, 0.58),
                  );
      children.add(
        TextSpan(
          text: showText,
          style: scriptScaledLemmaTextStyle(
            displayTitleStyle ?? baseTitleStyle,
            scriptName: row.scriptName.isEmpty ? null : row.scriptName,
            scriptCode: row.scriptCode.isEmpty ? null : row.scriptCode,
            learningFontSizeFromApi: row.learningFontSize,
            disableScaling: useTengwar,
            applyDbScriptSizing: applyLearningDbFontSizingToTitle,
            learningFontSizingContext: learningFontSizingContext,
          ).copyWith(
            color: rowColor,
            fontFamily: useTengwar ? 'TengwarAnnatar' : null,
          ),
        ),
      );
    }
    return children;
  }

  String toSentenceCase(String value) => dictionaryLemmaSentenceCase(value);

  String singleLineWordText(String value) =>
      value.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();
}
