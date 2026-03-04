import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_button.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/utils/language_emoji.dart';
import 'package:archipelago/src/utils/tengwar_transcribe.dart';

/// Widget that displays concept content (term, IPA, description)
/// with toggle functionality between learning and native language
class ConceptContentCardWidget extends StatefulWidget {
  final Map<String, dynamic> learningLemma;
  final Map<String, dynamic>? nativeLemma;
  final dynamic conceptId;
  final bool autoPlay;
  final bool showNativeByDefault;
  final bool showDescription;

  const ConceptContentCardWidget({
    super.key,
    required this.learningLemma,
    this.nativeLemma,
    this.conceptId,
    this.autoPlay = false,
    this.showNativeByDefault = false,
    this.showDescription = true,
  });

  @override
  State<ConceptContentCardWidget> createState() => _ConceptContentCardWidgetState();
}

class _ConceptContentCardWidgetState extends State<ConceptContentCardWidget> with SingleTickerProviderStateMixin {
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
      setState(() => _grammarExpanded = false);
      _grammarAnimation.reverse().then((_) {
        if (mounted) setState(() => _grammarItems = null);
      });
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
    final learningTerm = widget.learningLemma['translation'] as String? ?? 'Unknown';
    final learningIpa = widget.learningLemma['ipa'] as String?;
    final learningDescription = widget.learningLemma['description'] as String?;
    final learningLanguageCode = (widget.learningLemma['language_code'] as String? ?? '').toLowerCase();
    final learningAudioPath = widget.learningLemma['audio_path'] as String?;
    final learningLemmaId = widget.learningLemma['id'] as int?;

    final nativeTerm = widget.nativeLemma?['translation'] as String?;
    final nativeDescription = widget.nativeLemma?['description'] as String?;
    final nativeIpa = widget.nativeLemma?['ipa'] as String?;
    final nativeLanguageCode = widget.nativeLemma != null
        ? (widget.nativeLemma!['language_code'] as String? ?? '').toLowerCase()
        : null;

    final canToggle = widget.nativeLemma != null;

    // Determine if we should autoplay for this build
    final shouldAutoPlay = widget.autoPlay && !_hasAutoPlayed && _showingLearningLanguage;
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
              // Learning Term: Elvish = Tengwar only (Ring script); else Latin term. Emoji + audio unchanged.
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${LanguageEmoji.getEmoji(learningLanguageCode)} ',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    TextSpan(
                      text: learningLanguageCode == 'ev'
                          ? transcribeToTengwar(learningTerm)
                          : learningTerm,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontFamily: learningLanguageCode == 'ev'
                            ? 'TengwarAnnatar'
                            : null,
                      ),
                    ),
                    if (learningLemmaId != null)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 4.0),
                          child: LemmaAudioPlayer(
                            key: ValueKey('audio_${widget.conceptId}_$learningLemmaId'),
                            lemmaId: learningLemmaId,
                            audioPath: learningAudioPath,
                            term: learningTerm,
                            description: learningDescription,
                            languageCode: learningLanguageCode,
                            iconSize: 18.0,
                            autoPlay: shouldAutoPlay,
                          ),
                        ),
                      ),
                    if (learningLemmaId != null)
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
                              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              // Inline grammatical breakdown (bullets only, with fade) — between phrase and IPA
              if (_grammarItems != null) ...[
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () {},
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedBuilder(
                    animation: _grammarAnimation,
                    builder: (context, child) {
                      return ClipRect(
                        child: Align(
                          alignment: Alignment.topCenter,
                          heightFactor: _grammarAnimation.value,
                          child: FadeTransition(
                            opacity: _grammarAnimation,
                            child: child,
                          ),
                        ),
                      );
                    },
                    child: _buildGrammarBullets(context),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              // IPA (IPA symbols only; never Tengwar)
              if (learningIpa != null && learningIpa.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '/$learningIpa/',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              
              // Learning Description: Elvish = Tengwar only; else Latin
              if (widget.showDescription && learningDescription != null && learningDescription.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  learningLanguageCode == 'ev'
                      ? transcribeToTengwar(learningDescription)
                      : learningDescription,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    fontFamily: learningLanguageCode == 'ev'
                        ? 'TengwarAnnatar'
                        : null,
                  ),
                ),
              ],
            ] else ...[
              // Native Term: Elvish = Tengwar only; else Latin
              if (nativeLanguageCode != null)
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${LanguageEmoji.getEmoji(nativeLanguageCode)} ',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      TextSpan(
                        text: nativeLanguageCode == 'ev'
                            ? transcribeToTengwar(nativeTerm ?? '')
                            : (nativeTerm ?? 'Unknown'),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontFamily: nativeLanguageCode == 'ev'
                              ? 'TengwarAnnatar'
                              : null,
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
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                )
              else
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: nativeLanguageCode == 'ev'
                            ? transcribeToTengwar(nativeTerm ?? '')
                            : (nativeTerm ?? 'Unknown'),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontFamily: nativeLanguageCode == 'ev'
                              ? 'TengwarAnnatar'
                              : null,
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
                                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              // Native IPA (IPA symbols only)
              if (nativeIpa != null && nativeIpa.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '/$nativeIpa/',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              
              // Native Description: Elvish = Tengwar only; else Latin
              if (widget.showDescription && nativeDescription != null && nativeDescription.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  nativeLanguageCode == 'ev'
                      ? transcribeToTengwar(nativeDescription)
                      : nativeDescription,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                    fontFamily: nativeLanguageCode == 'ev'
                        ? 'TengwarAnnatar'
                        : null,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGrammarBullets(BuildContext context) {
    final theme = Theme.of(context);
    final items = _grammarItems!;
    return Padding(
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
                          color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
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
  }
}

