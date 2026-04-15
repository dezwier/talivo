import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_widget.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/edit_lemma_drawer.dart';
import 'package:archipelago/src/features/create/data/lemma_service.dart';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/dictionary/data/lemma_audio_service.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:provider/provider.dart';

Widget _tapAction(
  BuildContext context, {
  required IconData icon,
  required String label,
  VoidCallback? onPressed,
  bool isBusy = false,
}) {
  final theme = Theme.of(context);
  final disabled = onPressed == null || isBusy;
  return Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: isBusy ? null : onPressed,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: isBusy
                  ? CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    )
                  : Icon(
                      icon,
                      size: 20,
                      color: disabled
                          ? theme.colorScheme.onSurface.withValues(alpha: 0.38)
                          : theme.colorScheme.onSurface,
                    ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 9,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    ),
  );
}

class SlidableLemmaWidget extends StatefulWidget {
  final DictionaryCard card;
  final String languageCode;
  final bool showDescription;
  final bool showExtraInfo;
  final bool mutedTitle;
  final bool showGrammarTags;

  /// When false (e.g. native language), audio/grammar buttons are hidden in the lemma row.
  final bool showAudio;
  final bool centeredLayout;
  final void Function(String audioUrl)? onAudioUrlUpdated;

  /// When true, lemma can be swiped to reveal edit/regenerate actions (concept drawer only).
  final bool enableSlidable;
  final bool isOwner;
  final int? conceptId;
  final String? conceptTerm;
  final String? conceptDescription;
  final String? conceptAttribution;
  final VoidCallback? onLemmaUpdated;
  final List<GrammarBreakdownItem>? initialExpandedGrammarItems;
  final ValueChanged<List<GrammarBreakdownItem>?>? onGrammarExpandedItemsChanged;

  /// Learning-language script filter (same as Cards filter); only applies when [languageCode] is the target language.
  final String? targetLanguageCodeForScriptFilter;
  final List<String>? enabledLearningScriptCodes;

  const SlidableLemmaWidget({
    super.key,
    required this.card,
    required this.languageCode,
    this.showDescription = true,
    this.showExtraInfo = true,
    this.mutedTitle = false,
    this.showGrammarTags = true,
    this.showAudio = true,
    this.centeredLayout = false,
    this.onAudioUrlUpdated,
    this.enableSlidable = false,
    this.isOwner = false,
    this.conceptId,
    this.conceptTerm,
    this.conceptDescription,
    this.conceptAttribution,
    this.onLemmaUpdated,
    this.initialExpandedGrammarItems,
    this.onGrammarExpandedItemsChanged,
    this.targetLanguageCodeForScriptFilter,
    this.enabledLearningScriptCodes,
  });

  @override
  State<SlidableLemmaWidget> createState() => _SlidableLemmaWidgetState();
}

class _SlidableLemmaWidgetState extends State<SlidableLemmaWidget> {
  bool _isRegeneratingAi = false;
  bool _isRegeneratingSound = false;
  bool _isLoadingGrammar = false;

  /// null = not checked yet, true = can call grammar API, false = quota reached (no cache)
  bool? _grammarQuotaAvailable;
  final GlobalKey<LanguageLemmaWidgetState> _lemmaKey =
      GlobalKey<LanguageLemmaWidgetState>();

  @override
  void initState() {
    super.initState();
    if (widget.enableSlidable &&
        widget.showAudio &&
        widget.card.id != 0 &&
        widget.card.entryKind != 'word') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkGrammarQuota());
    }
  }

  @override
  void didUpdateWidget(covariant SlidableLemmaWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.card.id != oldWidget.card.id && widget.card.id != 0) {
      _grammarQuotaAvailable = null;
      if (widget.enableSlidable &&
          widget.showAudio &&
          widget.card.entryKind != 'word') {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _checkGrammarQuota());
      }
    }
  }

  Future<void> _checkGrammarQuota() async {
    if (!mounted) return;
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) {
      if (mounted) setState(() => _grammarQuotaAvailable = false);
      return;
    }
    final quotaResult = await GrammarBreakdownService.getDailyQuota();
    if (!mounted) return;
    if (quotaResult['success'] == true && quotaResult['data'] != null) {
      final data = quotaResult['data'] as Map<String, dynamic>;
      final remaining = data['remaining_today'] as int? ??
          data['remainingToday'] as int? ??
          1;
      if (remaining > 0) {
        setState(() => _grammarQuotaAvailable = true);
        return;
      }
    }
    final cachedExists = await GrammarBreakdownService.getCachedExists(
      lemmaId: widget.card.id,
      explanationLanguageCode: user.langNative,
    );
    if (mounted) setState(() => _grammarQuotaAvailable = cachedExists);
  }

  @override
  Widget build(BuildContext context) {
    Widget content = LanguageLemmaWidget(
      key: _lemmaKey,
      card: widget.card,
      languageCode: widget.languageCode,
      targetLanguageCodeForScriptFilter: widget.targetLanguageCodeForScriptFilter,
      enabledLearningScriptCodes: widget.enabledLearningScriptCodes,
      showDescription: widget.showDescription,
      showExtraInfo: widget.showExtraInfo,
      mutedTitle: widget.mutedTitle,
      showGrammarTags: widget.showGrammarTags,
      showAudio: widget.showAudio,
      centeredLayout: widget.centeredLayout,
      onAudioUrlUpdated: widget.onAudioUrlUpdated,
      initialExpandedGrammarItems: widget.initialExpandedGrammarItems,
      onGrammarExpandedItemsChanged: widget.onGrammarExpandedItemsChanged,
    );
    // Min height only when slidable (learning language); native has no slider so no min height
    if (widget.enableSlidable && widget.showAudio) {
      const kMinLemmaRowHeight = 72.0;
      const kMinLemmaRowHeightPlaceholder = 44.0;
      final minH = widget.card.id == 0
          ? kMinLemmaRowHeightPlaceholder
          : kMinLemmaRowHeight;
      content = ConstrainedBox(
        constraints: BoxConstraints(minHeight: minH),
        child: content,
      );
    }

    if (!widget.enableSlidable || !widget.isOwner || !widget.showAudio) {
      return content;
    }

    final l10n = AppLocalizations.of(context)!;
    final canRegenerateAi = widget.conceptId != null &&
        widget.conceptTerm != null &&
        widget.conceptTerm!.trim().isNotEmpty;
    final theme = Theme.of(context);
    final bgColor = theme.colorScheme.surfaceContainerHighest;
    return Slidable(
      key: ValueKey('slidable_lemma_${widget.card.id}'),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        extentRatio: 0.55,
        children: [
          CustomSlidableAction(
            onPressed: (_) {},
            backgroundColor: bgColor,
            autoClose: false,
            padding: EdgeInsets.zero,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isPlaceholder = widget.card.id == 0;
                const kActionContentHeightFull = 72.0;
                const kActionContentHeightPlaceholder = 44.0;
                final kActionContentHeight = isPlaceholder
                    ? kActionContentHeightPlaceholder
                    : kActionContentHeightFull;
                final isWordLemma = widget.card.entryKind == 'word';
                final canGrammar = !isWordLemma &&
                    widget.card.id != 0 &&
                    (_grammarQuotaAvailable != false) &&
                    !_isLoadingGrammar;
                return Container(
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  color: bgColor,
                  alignment: Alignment.center,
                  child: SizedBox(
                    height: kActionContentHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 4, horizontal: 6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _tapAction(
                                context,
                                icon: Icons.edit,
                                label: l10n.commonEditButton,
                                onPressed: _openEditLemmaDrawer,
                              ),
                              const SizedBox(width: 8),
                              _tapAction(
                                context,
                                icon: Icons.auto_fix_high,
                                label: l10n.lemmaActionRegenerateLabel,
                                onPressed:
                                    canRegenerateAi ? _onRegenerateAi : null,
                                isBusy: _isRegeneratingAi,
                              ),
                            ],
                          ),
                          if (!isPlaceholder) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _tapAction(
                                  context,
                                  icon: Icons.volume_up,
                                  label: l10n.lemmaActionSoundLabel,
                                  onPressed: _onRegenerateSound,
                                  isBusy: _isRegeneratingSound,
                                ),
                                if (!isWordLemma) ...[
                                  const SizedBox(width: 8),
                                  _tapAction(
                                    context,
                                    icon: Icons.search,
                                    label: l10n.lemmaActionGrammarLabel,
                                    onPressed: canGrammar
                                        ? _onGrammarBreakdown
                                        : null,
                                    isBusy: _isLoadingGrammar,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      child: content,
    );
  }

  void _openEditLemmaDrawer() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => EditLemmaDrawer(
        card: widget.card,
        onSaved: () {
          widget.onLemmaUpdated?.call();
          if (context.mounted) Navigator.of(ctx).pop();
        },
        onCancel: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  Future<void> _onRegenerateAi() async {
    if (widget.conceptId == null ||
        widget.conceptTerm == null ||
        widget.conceptTerm!.trim().isEmpty) {
      if (mounted) {
        AppSnackbar.showWarning(
            context,
            AppLocalizations.of(context)!
                .lemmaRegenerateError('Missing concept data'));
      }
      return;
    }
    setState(() => _isRegeneratingAi = true);
    try {
      final l10n = AppLocalizations.of(context)!;
      final quotaResult = await ConceptService.getDailyQuota();
      final remaining =
          (quotaResult['success'] == true && quotaResult['data'] != null)
              ? (quotaResult['data'] as Map<String, dynamic>)['remaining_today']
                  as int?
              : null;
      if (mounted && (remaining == null || remaining <= 0)) {
        AppSnackbar.showError(context, l10n.lemmaRegenerateQuotaExceeded);
        return;
      }
      final result = await LemmaService.generateLemma(
        term: widget.conceptTerm!.trim(),
        targetLanguage: widget.languageCode,
        description: widget.conceptDescription?.trim().isNotEmpty == true
            ? widget.conceptDescription
            : null,
        attribution: widget.conceptAttribution?.trim().isNotEmpty == true
            ? widget.conceptAttribution
            : null,
        conceptId: widget.conceptId,
      );
      if (!mounted) return;
      if (result['success'] != true) {
        AppSnackbar.showError(
            context,
            l10n.lemmaRegenerateError(
                result['message'] as String? ?? 'Unknown error'));
        return;
      }
      widget.onLemmaUpdated?.call();
      AppSnackbar.showSuccess(context, l10n.lemmaRegenerateAiSuccess);
    } finally {
      if (mounted) setState(() => _isRegeneratingAi = false);
    }
  }

  Future<void> _onRegenerateSound() async {
    setState(() => _isRegeneratingSound = true);
    try {
      final l10n = AppLocalizations.of(context)!;
      final result = await LemmaAudioService.generateAudio(
        lemmaId: widget.card.id,
        term: widget.card.translation,
        description: widget.card.description,
        languageCode: widget.card.languageCode,
      );
      if (!mounted) return;
      if (result['success'] != true) {
        AppSnackbar.showError(
            context,
            l10n.lemmaRegenerateSoundError(
                result['message'] as String? ?? 'Unknown error'));
        return;
      }
      // Don't call onAudioUrlUpdated/onLemmaUpdated here so the slide stays open (they trigger full reload).
      // Server has new audio; playback URL is by lemma ID so next play will use the new file.
      AppSnackbar.showSuccess(context, l10n.lemmaRegenerateSoundSuccess);
    } finally {
      if (mounted) setState(() => _isRegeneratingSound = false);
    }
  }

  Future<void> _onGrammarBreakdown() async {
    if (widget.card.entryKind == 'word') return;
    final user = context.read<AuthProvider>().currentUser;
    final l10n = AppLocalizations.of(context)!;
    if (user == null) {
      AppSnackbar.showWarning(
        context,
        l10n.grammarBreakdownSignInRequired,
      );
      return;
    }
    final quotaResult = await GrammarBreakdownService.getDailyQuota();
    if (quotaResult['success'] == true && quotaResult['data'] != null) {
      final data = quotaResult['data'] as Map<String, dynamic>;
      final remaining = data['remaining_today'] as int? ??
          data['remainingToday'] as int? ??
          1;
      if (remaining == 0) {
        final cachedExists = await GrammarBreakdownService.getCachedExists(
          lemmaId: widget.card.id,
          explanationLanguageCode: user.langNative,
        );
        if (!cachedExists) {
          if (user.isSubscriber) {
            AppSnackbar.showWarning(
              context,
              l10n.grammarBreakdownDailyLimitReached,
            );
          } else {
            showPremiumComparisonDrawer(context);
          }
          return;
        }
      }
    }
    setState(() => _isLoadingGrammar = true);
    try {
      final result = await GrammarBreakdownService.getBreakdown(
        lemmaId: widget.card.id,
        explanationLanguageCode: user.langNative,
        userId: user.id,
        forceRefresh: true,
      );
      if (!mounted) return;
      _lemmaKey.currentState?.expandGrammarWith(result.breakdown);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 403 &&
          (e.message.contains('Daily limit') ||
              e.message.contains('limit reached'))) {
        if (user.isSubscriber) {
          AppSnackbar.showWarning(
              context, l10n.grammarBreakdownDailyLimitReached);
        } else {
          showPremiumComparisonDrawer(context);
        }
      } else {
        AppSnackbar.showError(context, l10n.grammarBreakdownLoadError);
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, l10n.grammarBreakdownLoadError);
    } finally {
      if (mounted) setState(() => _isLoadingGrammar = false);
    }
  }
}
