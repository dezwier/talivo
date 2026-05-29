import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_admin_long_press_shell.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_button.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_text_helpers.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:archipelago/src/utils/learning_font_sizing_context_builder.dart';
import 'package:archipelago/src/utils/text_utils.dart';

/// Widget that displays concept content (term, IPA, description)
/// with toggle functionality between learning and native language
class ConceptContentCardWidget extends StatefulWidget {
  final Map<String, dynamic> learningLemma;
  final Map<String, dynamic>? nativeLemma;
  final dynamic conceptId;
  final bool autoPlay;
  final bool showNativeByDefault;
  final bool showDescription;

  /// When set, script font multipliers apply only if [learningLemma] matches this
  /// learning language code (e.g. lesson [learningLanguage]).
  final String? sessionLearningLanguageCode;

  /// When true, [LemmaAudioPlayer] shows the volume icon even before `audio_path` exists
  /// (avoids the “load audio” sparkle in compact lesson layouts).
  final bool alwaysShowVolumeIconForAudio;

  /// When false, hides the grammar breakdown control and inline expansion (e.g. match info → image).
  final bool showGrammarBreakdown;
  final bool useRamillasForTerm;

  const ConceptContentCardWidget({
    super.key,
    required this.learningLemma,
    this.nativeLemma,
    this.conceptId,
    this.autoPlay = false,
    this.showNativeByDefault = false,
    this.showDescription = true,
    this.sessionLearningLanguageCode,
    this.alwaysShowVolumeIconForAudio = false,
    this.showGrammarBreakdown = true,
    this.useRamillasForTerm = false,
  });

  @override
  State<ConceptContentCardWidget> createState() =>
      _ConceptContentCardWidgetState();
}

class _ConceptContentCardWidgetState extends State<ConceptContentCardWidget>
    with SingleTickerProviderStateMixin {
  bool _showingLearningLanguage = true;
  bool _hasAutoPlayed = false;
  bool _grammarExpanded = false;
  List<GrammarBreakdownItem>? _grammarItems;
  late final AnimationController _grammarAnimation;

  @override
  void initState() {
    super.initState();
    _showingLearningLanguage = !widget.showNativeByDefault;
    _grammarAnimation = AnimationController(
      duration: const Duration(milliseconds: 220),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _grammarAnimation.dispose();
    super.dispose();
  }

  void _onGrammarToggle(GrammarBreakdownResult? result) {
    if (result == null) {
      setState(() {
        _grammarExpanded = false;
        _grammarItems = null;
      });
      _grammarAnimation.reverse();
    } else {
      setState(() {
        _grammarItems = result.breakdown;
        _grammarExpanded = true;
      });
      _grammarAnimation.forward();
    }
  }

  @override
  void didUpdateWidget(ConceptContentCardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset autoplay flag if concept changed
    if (widget.conceptId != oldWidget.conceptId) {
      _hasAutoPlayed = false;
    }
    // If autoPlay changed from false to true, reset the flag to allow autoplay
    if (widget.autoPlay && !oldWidget.autoPlay) {
      _hasAutoPlayed = false;
    }
  }

  void _toggleLanguage() {
    if (widget.nativeLemma != null) {
      setState(() {
        _showingLearningLanguage = !_showingLearningLanguage;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final learningTerm =
        widget.learningLemma['translation'] as String? ?? 'Unknown';
    final learningDescription = normalizedDescriptionText(
      widget.learningLemma['description'] as String?,
    );
    final learningLanguageCode =
        (widget.learningLemma['language_code'] as String? ?? '').toLowerCase();
    final learningAudioPath = widget.learningLemma['audio_path'] as String?;
    final learningLemmaId = widget.learningLemma['id'] as int?;

    final nativeTerm = widget.nativeLemma?['translation'] as String?;
    final nativeDescription = normalizedDescriptionText(
      widget.nativeLemma?['description'] as String?,
    );
    final nativeLanguageCode = widget.nativeLemma != null
        ? (widget.nativeLemma!['language_code'] as String? ?? '').toLowerCase()
        : null;

    final canToggle = widget.nativeLemma != null;
    final learningScriptMeta = scriptMetaFromLemmaJson(widget.learningLemma);
    final applyLearningScriptSizing = applyLearningScriptDbFontSizingForLemma(
      lemmaLanguageCode: learningLanguageCode,
      sessionLearningLanguageCode: widget.sessionLearningLanguageCode,
      entryKind: entryKindFromLemmaJson(widget.learningLemma),
    );
    final learningFontSizingContext = learningFontSizingContextFromSessionCodes(
      sessionLearningLanguageCode: widget.sessionLearningLanguageCode,
      sessionNativeLanguageCode:
          context.read<AuthProvider?>()?.currentUser?.langNative,
    );
    final languages =
        Provider.of<LanguagesProvider>(context, listen: false).languages;
    final grammarVisibility = dictionaryLemmaGrammarVisibilityForLanguage(
      learningLanguageCode,
      languages,
    );
    final learningIpaMetadataLine = lemmaJsonIpaAndWordMetadataLine(
      widget.learningLemma,
      showGender: grammarVisibility.showGender,
      showArticle: grammarVisibility.showArticle,
    );

    // Determine if we should autoplay for this build
    final shouldAutoPlay =
        widget.autoPlay && !_hasAutoPlayed && _showingLearningLanguage;
    if (shouldAutoPlay) {
      _hasAutoPlayed = true;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18.0, horizontal: 42.0),
      child: InkWell(
        onTap: canToggle ? _toggleLanguage : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Show learning or native language based on state
            if (_showingLearningLanguage) ...[
              // Learning Term: Elvish = Tengwar only (Ring script); else Latin term.
              Text.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: LanguageFlagWidget(
                          languageCode: learningLanguageCode,
                          size: 20,
                        ),
                      ),
                    ),
                    ...textSpansForSingleScriptPhrase(
                      learningLanguageCode == 'ev'
                          ? transcribeToTengwar(learningTerm)
                          : learningTerm,
                      Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                                fontFamily: learningLanguageCode == 'ev'
                                    ? 'TengwarAnnatar'
                                    : (widget.useRamillasForTerm
                                        ? 'tt_ramilas'
                                        : null),
                              ) ??
                          const TextStyle(fontWeight: FontWeight.bold),
                      scriptName: learningScriptMeta.scriptName,
                      scriptCode: learningScriptMeta.scriptCode,
                      learningFontSizeFromApi:
                          learningScriptMeta.learningFontSize,
                      useTengwarFont: learningLanguageCode == 'ev',
                      applyDbScriptSizing: applyLearningScriptSizing,
                      learningFontSizingContext: learningFontSizingContext,
                    ),
                    if (learningLemmaId != null)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 4.0),
                          child: LemmaAudioPlayer(
                            key: ValueKey(
                                'audio_${widget.conceptId}_$learningLemmaId'),
                            lemmaId: learningLemmaId,
                            audioPath: learningAudioPath,
                            term: learningTerm,
                            description: learningDescription,
                            languageCode: learningLanguageCode,
                            useTermOverrideWhenGenerating: true,
                            iconSize: 18.0,
                            autoPlay: shouldAutoPlay,
                            alwaysShowVolumeIcon:
                                widget.alwaysShowVolumeIconForAudio,
                          ),
                        ),
                      ),
                    if (canToggle)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 4.0),
                          child: GestureDetector(
                            onTap: _toggleLanguage,
                            child: Icon(
                              Icons.touch_app,
                              size: 18.0,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                textAlign: TextAlign.center,
              ),
              if (learningIpaMetadataLine != null) ...[
                const SizedBox(height: 8),
                Text(
                  learningIpaMetadataLine,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontSize: AppTypography.scaleFontSize(13),
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withValues(alpha: 0.7),
                      ),
                ),
              ],

              // Learning Description: Elvish = Tengwar only; else Latin; optional grammar button inline at end
              if (widget.showDescription &&
                  ((learningDescription != null &&
                          learningDescription.isNotEmpty) ||
                      (widget.showGrammarBreakdown &&
                          learningLemmaId != null))) ...[
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    children: [
                      if (learningDescription != null &&
                          learningDescription.isNotEmpty)
                        ...textSpansForSingleScriptPhrase(
                          learningLanguageCode == 'ev'
                              ? transcribeToTengwar(learningDescription)
                              : learningDescription,
                          Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.6),
                                    fontFamily: learningLanguageCode == 'ev'
                                        ? 'TengwarAnnatar'
                                        : null,
                                  ) ??
                              TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.6),
                              ),
                          scriptName: learningScriptMeta.scriptName,
                          scriptCode: learningScriptMeta.scriptCode,
                          learningFontSizeFromApi:
                              learningScriptMeta.learningFontSize,
                          useTengwarFont: learningLanguageCode == 'ev',
                          applyDbScriptSizing: applyLearningScriptSizing,
                          learningFontSizingContext: learningFontSizingContext,
                        ),
                      if (widget.showGrammarBreakdown &&
                          learningLemmaId != null)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4.0),
                            child: GrammarBreakdownButton(
                              lemmaId: learningLemmaId,
                              iconSize: 18.0,
                              isExpanded: _grammarExpanded,
                              onToggleExpand: _onGrammarToggle,
                            ),
                          ),
                        ),
                    ],
                  ),
                  textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                  textAlign: TextAlign.center,
                ),
              ],
              // Grammar breakdown unfolds below description (height + fade)
              if (widget.showGrammarBreakdown)
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOut,
                  alignment: Alignment.topCenter,
                  child: _grammarItems == null
                      ? const SizedBox.shrink()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 6),
                            AnimatedBuilder(
                              animation: _grammarAnimation,
                              builder: (context, child) => ClipRect(
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  heightFactor: _grammarAnimation.value,
                                  child: child,
                                ),
                              ),
                              child: FadeTransition(
                                opacity: _grammarAnimation,
                                child: _buildGrammarBullets(context),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                ),
            ] else ...[
              // Native Term: Elvish = Tengwar only; else Latin
              if (nativeLanguageCode != null)
                Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: LanguageFlagWidget(
                            languageCode: nativeLanguageCode,
                            size: 20,
                          ),
                        ),
                      ),
                      ...textSpansForSingleScriptPhrase(
                        nativeLanguageCode == 'ev'
                            ? transcribeToTengwar(nativeTerm ?? '')
                            : (nativeTerm ?? 'Unknown'),
                        Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  fontFamily: nativeLanguageCode == 'ev'
                                      ? 'TengwarAnnatar'
                                      : (widget.useRamillasForTerm
                                          ? 'tt_ramilas'
                                          : null),
                                ) ??
                            const TextStyle(fontWeight: FontWeight.bold),
                        applyDbScriptSizing: false,
                        useTengwarFont: nativeLanguageCode == 'ev',
                      ),
                      if (canToggle)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4.0),
                            child: GestureDetector(
                              onTap: _toggleLanguage,
                              child: Icon(
                                Icons.touch_app,
                                size: 18.0,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                  textAlign: TextAlign.center,
                )
              else
                Text.rich(
                  TextSpan(
                    children: [
                      ...textSpansForSingleScriptPhrase(
                        nativeLanguageCode == 'ev'
                            ? transcribeToTengwar(nativeTerm ?? '')
                            : (nativeTerm ?? 'Unknown'),
                        Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  fontFamily: nativeLanguageCode == 'ev'
                                      ? 'TengwarAnnatar'
                                      : (widget.useRamillasForTerm
                                          ? 'tt_ramilas'
                                          : null),
                                ) ??
                            const TextStyle(fontWeight: FontWeight.bold),
                        applyDbScriptSizing: false,
                        useTengwarFont: nativeLanguageCode == 'ev',
                      ),
                      if (canToggle)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4.0),
                            child: GestureDetector(
                              onTap: _toggleLanguage,
                              child: Icon(
                                Icons.touch_app,
                                size: 18.0,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                  textAlign: TextAlign.center,
                ),
              if (widget.showDescription &&
                  nativeLanguageCode != null &&
                  nativeDescription != null &&
                  nativeDescription.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    children: textSpansForSingleScriptPhrase(
                      nativeLanguageCode == 'ev'
                          ? transcribeToTengwar(nativeDescription)
                          : nativeDescription,
                      Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.6),
                                fontFamily: nativeLanguageCode == 'ev'
                                    ? 'TengwarAnnatar'
                                    : null,
                              ) ??
                          TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.6),
                          ),
                      applyDbScriptSizing: false,
                      useTengwarFont: nativeLanguageCode == 'ev',
                    ),
                  ),
                  textHeightBehavior: kScriptAwareRichTextHeightBehavior,
                  textAlign: TextAlign.center,
                ),
              ],
              // Native: term + optional description (no IPA/audio)
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGrammarBullets(BuildContext context) {
    final theme = Theme.of(context);
    final items = _grammarItems!;
    final user = context.watch<AuthProvider?>()?.currentUser;
    final lemmaId = widget.learningLemma['id'] as int?;
    final column = Padding(
      padding: const EdgeInsets.only(left: 24, right: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: items.map((item) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    '•',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.wordGroup,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.explanation,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.8),
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
    final expl = user?.langNative.trim() ?? '';
    if (user?.isAdmin != true ||
        lemmaId == null ||
        lemmaId == 0 ||
        expl.isEmpty) {
      return column;
    }
    return GrammarBreakdownAdminLongPressShell(
      isAdmin: true,
      lemmaId: lemmaId,
      explanationLanguageCode: expl.toLowerCase(),
      userId: user!.id,
      onRegenerated: (r) {
        setState(() => _grammarItems = r.breakdown);
      },
      child: column,
    );
  }
}
