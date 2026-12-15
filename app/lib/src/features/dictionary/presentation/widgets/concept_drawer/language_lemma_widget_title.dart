part of 'language_lemma_widget.dart';

/// Private title-building helpers for [LanguageLemmaWidgetState].
///
/// Kept as a `part` so the State class stays small and readable while preserving
/// access to its private members.
extension LanguageLemmaWidgetTitle on LanguageLemmaWidgetState {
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
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
          fontFamily: AppTypography.wordFontFamily,
        ) ??
        TextStyle(
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
          fontFamily: AppTypography.wordFontFamily,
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
      // A script that repeats the first is left out, but not Tengwar: it holds the
      // Latin text and is drawn in other letters.
      if (dec.isEmpty ||
          (dec == primaryRaw.trim() && !isTengwarScript(row.scriptCode))) {
        continue;
      }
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

  static const double _kLemmaTitleFlagTrailingGap = 8;
  static const double _kLemmaTitleAudioLeadingGap = 6;
  static const double _kLemmaTitleFitSlack = 1;
  static const String _kFirstStrongIsolate = '\u2068';
  static const String _kPopDirectionalIsolate = '\u2069';

  double lemmaTitleFlagSize(TextStyle? displayTitleStyle) {
    final baseSize =
        (displayTitleStyle ?? getTitleTextStyle(context)).fontSize ?? 22;
    return (baseSize * 1).clamp(16.0, 34.0);
  }

  bool wordLemmaInlineTitleFits(
    BuildContext context, {
    required List<InlineSpan> scriptSpans,
    required double maxWidth,
    required double leadingChromeWidth,
    required double trailingChromeWidth,
  }) {
    if (!maxWidth.isFinite || maxWidth <= 0) return true;
    if (scriptSpans.isEmpty) return true;
    final painter = TextPainter(
      text: TextSpan(children: scriptSpans),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
    )..layout();
    final total = painter.width +
        leadingChromeWidth +
        trailingChromeWidth +
        _kLemmaTitleFitSlack;
    painter.dispose();
    return total <= maxWidth;
  }

  Widget buildDisplayedLemmaTitle(
    BuildContext context, {
    required bool isPlaceholder,
    required bool isWordLemma,
    required bool isPhraseOrSentence,
    required bool isCenteredLayout,
    required bool isAdminUser,
    required bool inlineLemmaAudio,
    required double syncedAudioIconSize,
    required TextStyle? displayTitleStyle,
    required bool applyLearningDbFontSizingToTitle,
    required bool useFullCardScriptRowsForTitle,
    required LearningFontSizingContext? learningFontSizingContext,
    required List<DictionaryCardScriptText> displayScriptTexts,
    required List<DictionaryCardScriptText> metaScriptTexts,
    required String displayPrimaryText,
    required List<String> displaySecondaryScriptTexts,
  }) {
    List<InlineSpan> titleChildren({
      required bool forceSecondaryInline,
      required bool forceSecondaryOnNewLine,
      bool includeLeadingFlag = true,
    }) {
      return buildLemmaTitleRichChildren(
        context,
        isPlaceholder: isPlaceholder,
        displayTitleStyle: displayTitleStyle,
        applyLearningDbFontSizingToTitle: applyLearningDbFontSizingToTitle,
        useFullCardScriptRowsForTitle: useFullCardScriptRowsForTitle,
        learningFontSizingContext: learningFontSizingContext,
        displayScriptTexts: displayScriptTexts,
        metaScriptTexts: metaScriptTexts,
        displayPrimaryText: displayPrimaryText,
        displaySecondaryScriptTexts: displaySecondaryScriptTexts,
        isPhraseOrSentence: isPhraseOrSentence,
        forceSecondaryInline: forceSecondaryInline,
        forceSecondaryOnNewLine: forceSecondaryOnNewLine,
        titlePrimaryColor: widget.titlePrimaryColor,
        titleSecondaryColor: widget.titleSecondaryColor,
        includeLeadingFlag: includeLeadingFlag,
      );
    }

    // The player draws nothing for a language without speech: then the title
    // keeps no room for it, or the last line sits off centre.
    final audioLanguage = widget.card.languageCode.trim().toLowerCase();
    final showInlineAudio = inlineLemmaAudio &&
        (audioLanguage.isEmpty ||
            context.watch<LanguagesProvider>().hasTts(audioLanguage));

    List<InlineSpan> audioChildren() {
      if (!showInlineAudio) return const [];
      return [
        const WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox(width: _kLemmaTitleAudioLeadingGap),
        ),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: SizedBox(
            width: syncedAudioIconSize,
            height: syncedAudioIconSize,
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -2),
                child: LemmaAudioPlayer(
                  lemmaId: widget.card.id,
                  audioPath: widget.card.audioPath,
                  term: widget.card.translation,
                  description: widget.card.description,
                  languageCode: widget.card.languageCode,
                  onAudioUrlUpdated: widget.onAudioUrlUpdated,
                  iconSize: syncedAudioIconSize,
                  alwaysShowVolumeIcon: true,
                  enableForceRefreshOnLongPress: isAdminUser,
                  autoPlay: widget.lemmaAudioAutoPlay,
                ),
              ),
            ),
          ),
        ),
      ];
    }

    Widget richText({
      required bool forceSecondaryInline,
      required bool forceSecondaryOnNewLine,
    }) {
      return Text.rich(
        TextSpan(
          children: [
            ...titleChildren(
              forceSecondaryInline: forceSecondaryInline,
              forceSecondaryOnNewLine: forceSecondaryOnNewLine,
            ),
            ...audioChildren(),
          ],
        ),
        textHeightBehavior: kScriptAwareRichTextHeightBehavior,
        textAlign: isCenteredLayout ? TextAlign.center : TextAlign.start,
        overflow: TextOverflow.visible,
      );
    }

    if (!isWordLemma) {
      return richText(
        forceSecondaryInline: widget.forceSecondaryInline,
        forceSecondaryOnNewLine: widget.forceSecondaryOnNewLine,
      );
    }

    if (widget.forceSecondaryOnNewLine || displaySecondaryScriptTexts.isEmpty) {
      return richText(
        forceSecondaryInline: displaySecondaryScriptTexts.isEmpty
            ? widget.forceSecondaryInline
            : false,
        forceSecondaryOnNewLine: widget.forceSecondaryOnNewLine,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final flagSize = lemmaTitleFlagSize(displayTitleStyle);
        final fits = wordLemmaInlineTitleFits(
          context,
          scriptSpans: titleChildren(
            forceSecondaryInline: true,
            forceSecondaryOnNewLine: false,
            includeLeadingFlag: false,
          ),
          maxWidth: constraints.maxWidth,
          leadingChromeWidth: flagSize + _kLemmaTitleFlagTrailingGap,
          trailingChromeWidth: showInlineAudio
              ? _kLemmaTitleAudioLeadingGap + syncedAudioIconSize
              : 0,
        );
        return richText(
          forceSecondaryInline: fits,
          forceSecondaryOnNewLine: !fits,
        );
      },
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
    bool includeLeadingFlag = true,
  }) {
    final baseTitleStyle = getTitleTextStyle(context);
    final syncedFlagSize = lemmaTitleFlagSize(displayTitleStyle);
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
    final children = <InlineSpan>[];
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
      final rowScriptCode = row.scriptCode.isEmpty ? null : row.scriptCode;
      final scriptText =
          isPlaceholder ? row.text : textForScript(row.text, rowScriptCode);
      // Each script in its own bidi isolate: next to Arabic, the digit that
      // starts a romanization ("3eesh") would otherwise move to the far side.
      final showText = rows.length > 1
          ? '$_kFirstStrongIsolate$scriptText$_kPopDirectionalIsolate'
          : scriptText;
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
            scriptCode: isPlaceholder ? null : rowScriptCode,
            learningFontSizeFromApi: row.learningFontSize,
            applyDbScriptSizing: applyLearningDbFontSizingToTitle,
            learningFontSizingContext: learningFontSizingContext,
          ).copyWith(color: rowColor),
        ),
      );
    }
    if (!includeLeadingFlag) return children;
    return withLeadingFlag(
      children,
      languageCode: widget.languageCode,
      size: syncedFlagSize,
      gap: _kLemmaTitleFlagTrailingGap,
    );
  }

  String toSentenceCase(String value) => dictionaryLemmaSentenceCase(value);

  String singleLineWordText(String value) =>
      value.replaceAll(RegExp(r'\s*\n+\s*'), ' ').trim();
}
