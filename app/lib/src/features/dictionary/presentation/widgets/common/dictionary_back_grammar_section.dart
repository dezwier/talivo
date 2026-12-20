import 'dart:async' show unawaited;

import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_text_helper.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/first_learner_notice.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_admin_long_press_shell.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_bullets_column.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// Grammatical breakdown for the learning lemma (explanations in profile native), shown on dictionary card back.
///
/// Without one the back shows the native lemma instead (see
/// `_explanationBackLacksBreakdown`); this section then only fetches a
/// breakdown the server has, or shows a spinner while one is being made.
///
/// [optimisticBreakdown] is owned by [DictionaryItemWidget] state so it survives flipping the card away from the back.
/// It belongs to one lemma: the parent passes it only while [learningCard] is still that lemma, so a
/// card that changes language (the same concept, another learning language) never shows the notes
/// of the language before.
class DictionaryBackGrammarSection extends StatefulWidget {
  const DictionaryBackGrammarSection({
    super.key,
    required this.learningCard,
    required this.optimisticBreakdown,
    required this.onBreakdownGenerated,
    required this.onRefreshConcept,
    this.isAwaitingGeneratedLemma = false,
    this.isShown = false,
  });

  /// Target-language lemma (word or sentence); breakdown is keyed by this id.
  final DictionaryCard? learningCard;

  /// From parent state; survives flip. Combined with [learningCard.grammarBreakdown].
  final GrammarBreakdownResult? optimisticBreakdown;

  /// The lemma the breakdown was fetched or made for, and the breakdown.
  final void Function(int lemmaId, GrammarBreakdownResult result)
      onBreakdownGenerated;

  final Future<void> Function() onRefreshConcept;
  final bool isAwaitingGeneratedLemma;

  /// The card's back is turned to the user (it is also built unseen, to
  /// measure it). A breakdown the server does not have yet is then explained
  /// by [FirstLearnerNotice].
  final bool isShown;

  @override
  State<DictionaryBackGrammarSection> createState() =>
      _DictionaryBackGrammarSectionState();
}

class _DictionaryBackGrammarSectionState
    extends State<DictionaryBackGrammarSection> {
  String? _lastAutoFetchKey;

  /// The server has no breakdown of [DictionaryBackGrammarSection.learningCard] yet.
  bool _serverHasNone = false;

  @override
  void didUpdateWidget(covariant DictionaryBackGrammarSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final finishedExternalGeneration =
        oldWidget.isAwaitingGeneratedLemma && !widget.isAwaitingGeneratedLemma;
    if (finishedExternalGeneration) {
      unawaited(_autoFetchAndShowBreakdownIfReady());
    }
    if (oldWidget.learningCard?.id != widget.learningCard?.id) {
      _lastAutoFetchKey = null;
      _serverHasNone = false;
      unawaited(_autoFetchAndShowBreakdownIfReady());
    }
    if (widget.isShown && !oldWidget.isShown) _explainIfMissing();
  }

  void _explainIfMissing() {
    final card = widget.learningCard;
    if (!widget.isShown || !_serverHasNone || card == null) return;
    if (widget.isAwaitingGeneratedLemma) return;
    if (_hasVisibleBreakdown()) return;
    FirstLearnerNotice.missingBreakdown(context, card.languageCode);
  }

  bool _hasVisibleBreakdown() {
    final effectiveBreakdown =
        widget.optimisticBreakdown ?? widget.learningCard?.grammarBreakdown;
    final items = effectiveBreakdown?.breakdown ?? const <GrammarBreakdownItem>[];
    return items.isNotEmpty;
  }

  Future<void> _autoFetchAndShowBreakdownIfReady() async {
    if (!mounted || widget.isAwaitingGeneratedLemma) return;
    if (_hasVisibleBreakdown()) return;
    final card = widget.learningCard;
    if (card == null || card.id == 0 || !_isGrammarBreakdownEntryKind) return;
    final auth = context.read<AuthProvider?>();
    final user = auth?.currentUser;
    if (user == null) return;
    final nativeLanguageCode = user.langNative.trim().toLowerCase();
    if (nativeLanguageCode.isEmpty) return;

    final fetchKey = '${card.id}|${user.id}|$nativeLanguageCode';
    if (_lastAutoFetchKey == fetchKey) return;
    _lastAutoFetchKey = fetchKey;

    try {
      final result = await GrammarBreakdownService.getBreakdown(
        lemmaId: card.id,
        explanationLanguageCode: nativeLanguageCode,
        userId: user.id,
        generateIfMissing: false,
      );
      if (!mounted) return;
      if (result.breakdown.isNotEmpty) {
        widget.onBreakdownGenerated(card.id, result);
      } else if (widget.learningCard?.id == card.id) {
        _serverHasNone = true;
        _explainIfMissing();
      }
    } catch (_) {
      // Best effort: the back keeps the native lemma.
    }
  }

  /// Matches API [word, sentence] — same as backend grammar breakdown.
  bool get _isGrammarBreakdownEntryKind {
    final k = widget.learningCard?.entryKind?.trim().toLowerCase();
    return k == 'word' || k == 'sentence';
  }

  /// Older notes may predate the aspect prompt. Keep the saved pair visible
  /// without changing cached notes or replacing the native fallback on an empty back.
  List<GrammarBreakdownItem> _withVariant(
    DictionaryCard? card,
    List<GrammarBreakdownItem> items,
  ) {
    if (card == null || !card.variantInBreakdown) return items;
    final word = card.lemmaWord!;
    final text = word.variantText;
    if (text == null || text.isEmpty) return items;
    final counterpart = text.toLowerCase();
    if (items.any((item) =>
        item.wordGroup.toLowerCase().contains(counterpart) ||
        item.explanation.toLowerCase().contains(counterpart))) {
      return items;
    }
    final label = dictionaryCardVariantLabel(
      word.variantKind!,
      AppLocalizations.of(context)!,
    );
    if (label == null) return items;
    return [
      ...items,
      GrammarBreakdownItem(
        wordGroup: label,
        explanation: '${card.translation} → $text',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.watch<AuthProvider?>();
    final card = widget.learningCard;
    final missingCardButAwaiting = card == null && widget.isAwaitingGeneratedLemma;
    final hiddenForNonGrammarKind =
        card != null && !_isGrammarBreakdownEntryKind && !widget.isAwaitingGeneratedLemma;
    if (hiddenForNonGrammarKind) return const SizedBox.shrink();
    if (card == null && !missingCardButAwaiting) return const SizedBox.shrink();

    final effectiveBreakdown =
        widget.optimisticBreakdown ?? card?.grammarBreakdown;
    final items =
        effectiveBreakdown?.breakdown ?? const <GrammarBreakdownItem>[];
    final isBusy = widget.isAwaitingGeneratedLemma;
    if (!isBusy && items.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_autoFetchAndShowBreakdownIfReady());
      });
    }

    if (items.isNotEmpty) {
      final user = auth?.currentUser;
      final isAdmin = user?.isAdmin ?? false;
      final lemmaId = card?.id ?? 0;
      final explLang = user?.langNative.trim().toLowerCase() ?? '';
      final bullets = GrammarBreakdownBulletsColumn(
        items: _withVariant(card, items),
      );
      if (!isAdmin || user == null || explLang.isEmpty || lemmaId == 0) {
        return bullets;
      }
      return GrammarBreakdownAdminLongPressShell(
        isAdmin: true,
        lemmaId: lemmaId,
        explanationLanguageCode: explLang,
        userId: user.id,
        onRegenerated: (result) => widget.onBreakdownGenerated(lemmaId, result),
        onAfterRegenerated: widget.onRefreshConcept,
        child: bullets,
      );
    }

    // No breakdown: the card's back shows the native lemma instead, so this
    // only says one is on its way (a lemma being made, then its breakdown).
    if (!isBusy) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}
