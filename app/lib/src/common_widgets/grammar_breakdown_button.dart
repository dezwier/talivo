import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_admin_long_press_shell.dart';
import 'package:archipelago/src/common_widgets/grammar_breakdown_bullets_column.dart';

/// Button that fetches and shows a language-feature breakdown for a lemma in a bottom drawer.
/// Shown only when user is logged in. Place next to the lemma audio button.
/// When [onToggleExpand] is provided, tapping expands/collapses inline instead of opening the drawer.
class GrammarBreakdownButton extends StatefulWidget {
  final int lemmaId;
  /// If null, uses current user's native language from API.
  final String? explanationLanguageCode;
  final double iconSize;
  /// When set, inline mode: [isExpanded] reflects current state; tap calls with result (expand) or null (collapse).
  final bool isExpanded;
  final void Function(GrammarBreakdownResult?)? onToggleExpand;

  const GrammarBreakdownButton({
    super.key,
    required this.lemmaId,
    this.explanationLanguageCode,
    this.iconSize = 18.0,
    this.isExpanded = false,
    this.onToggleExpand,
  });

  /// Show the language-feature breakdown in a bottom drawer. Used by [GrammarBreakdownButton] and by slidable language-features action.
  /// [nativeLanguageCode] is used for the language flag when [result.nativeTranslation] is shown (e.g. user's native lang).
  static void showBreakdownDrawer(
    BuildContext context,
    GrammarBreakdownResult result, {
    required int lemmaId,
    String? nativeLanguageCode,
    required String explanationLanguageCode,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: true,
      enableDrag: true,
      builder: (ctx) => DraggableSheetWrapper(
        childBuilder: (scrollController) => _GrammarBreakdownDrawer(
          initialResult: result,
          lemmaId: lemmaId,
          explanationLanguageCode: explanationLanguageCode,
          nativeLanguageCodeForFlag: result.nativeTranslation != null
              ? (nativeLanguageCode ?? result.phraseLanguageCode)
              : null,
          scrollController: scrollController,
        ),
      ),
    );
  }

  @override
  State<GrammarBreakdownButton> createState() => _GrammarBreakdownButtonState();
}

/// Bottom drawer for language-feature breakdown (same style as topic drawer).
class _GrammarBreakdownDrawer extends StatefulWidget {
  const _GrammarBreakdownDrawer({
    required this.initialResult,
    required this.lemmaId,
    required this.explanationLanguageCode,
    this.nativeLanguageCodeForFlag,
    required this.scrollController,
  });

  final GrammarBreakdownResult initialResult;
  final int lemmaId;
  final String explanationLanguageCode;
  final String? nativeLanguageCodeForFlag;
  final ScrollController scrollController;

  @override
  State<_GrammarBreakdownDrawer> createState() => _GrammarBreakdownDrawerState();
}

class _GrammarBreakdownDrawerState extends State<_GrammarBreakdownDrawer> {
  late GrammarBreakdownResult _result;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
  }

  String get _fullSentence =>
      _result.breakdown.map((e) => e.wordGroup).join(' ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nativeTranslation = _result.nativeTranslation;
    final phraseLanguageCode = _result.phraseLanguageCode;
    final nativeLanguageCode = widget.nativeLanguageCodeForFlag;
    final user = context.watch<AuthProvider>().currentUser;
    final isAdmin = user?.isAdmin ?? false;
    final explNorm = widget.explanationLanguageCode.trim().toLowerCase();

    final bullets = GrammarBreakdownBulletsColumn(
      items: _result.breakdown,
      padding: EdgeInsets.zero,
    );
    final bulletsChild = isAdmin &&
            user != null &&
            explNorm.isNotEmpty &&
            widget.lemmaId > 0
        ? GrammarBreakdownAdminLongPressShell(
            isAdmin: true,
            lemmaId: widget.lemmaId,
            explanationLanguageCode: explNorm,
            userId: user.id,
            onRegenerated: (r) => setState(() => _result = r),
            child: bullets,
          )
        : bullets;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 0.0),
                child: Text(
                  AppLocalizations.of(context)?.grammarBreakdownTitle ??
                      'Grammatical Breakdown',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              Flexible(
                child: ListView(
                  controller: widget.scrollController,
                  padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 24.0),
                  children: [
                    if (nativeTranslation != null &&
                        nativeTranslation.isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (nativeLanguageCode != null &&
                              nativeLanguageCode.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: LanguageFlagWidget(
                                languageCode: nativeLanguageCode,
                                size: 20,
                              ),
                            ),
                          Expanded(
                            child: Text(
                              nativeTranslation,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w500,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (phraseLanguageCode != null &&
                            phraseLanguageCode.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(right: 8.0),
                            child: LanguageFlagWidget(
                              languageCode: phraseLanguageCode,
                              size: 20,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            _fullSentence,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w500,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20.0, 0, 20.0, 5.0),
                      child: bulletsChild,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GrammarBreakdownButtonState extends State<GrammarBreakdownButton> {
  bool _isLoading = false;
  /// Remaining grammar breakdowns today. Null until loaded or on error.
  int? _remainingToday;
  /// True if a cached breakdown exists for this lemma+language (so button stays enabled when quota exhausted).
  bool? _cachedForThisLemma;
  bool _quotaLoadRequested = false;

  Future<void> _loadQuotaAndExists(String? explanationLanguageCode) async {
    final results = await Future.wait([
      GrammarBreakdownService.getDailyQuota(),
      GrammarBreakdownService.getCachedExists(
        lemmaId: widget.lemmaId,
        explanationLanguageCode: explanationLanguageCode,
      ),
    ]);
    if (!mounted) return;
    final quotaResult = results[0] as Map<String, dynamic>;
    final cachedExists = results[1] as bool;
    if (quotaResult['success'] == true && quotaResult['data'] != null) {
      final data = quotaResult['data'] as Map<String, dynamic>;
      setState(() {
        _remainingToday = data['remaining_today'] as int? ?? data['remainingToday'] as int?;
        _cachedForThisLemma = cachedExists;
      });
    } else {
      setState(() => _cachedForThisLemma = cachedExists);
    }
  }

  Future<void> _onTap() async {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    final l10n = AppLocalizations.of(context);
    if (user == null) {
      AppSnackbar.showWarning(
        context,
        l10n?.grammarBreakdownSignInRequired ?? 'Sign in to see language feature breakdown',
      );
      return;
    }

    final inlineMode = widget.onToggleExpand != null;
    if (inlineMode && widget.isExpanded) {
      widget.onToggleExpand!(null);
      return;
    }

    // Quota exhausted and no cached breakdown: premium -> info message, free -> membership drawer
    final quotaExhausted = !user.isAdmin &&
        _remainingToday != null &&
        _remainingToday! == 0;
    final hasCached = _cachedForThisLemma == true;
    if (quotaExhausted && !hasCached) {
      if (user.isSubscriber) {
        AppSnackbar.showWarning(
          context,
          l10n?.grammarBreakdownDailyLimitReached ?? 'Daily limit reached. Resets at midnight in your timezone.',
        );
      } else {
        showPremiumComparisonDrawer(context);
      }
      return;
    }

    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final result = await GrammarBreakdownService.getBreakdown(
        lemmaId: widget.lemmaId,
        explanationLanguageCode: widget.explanationLanguageCode ?? user.langNative,
        userId: user.id,
      );
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (inlineMode) {
        widget.onToggleExpand!(result);
        await _loadQuotaAndExists(user.langNative);
      } else {
        _showBreakdownDrawer(result, nativeLanguageCode: user.langNative);
        await _loadQuotaAndExists(user.langNative);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      if (!user.isAdmin &&
          e.statusCode == 403 &&
          (e.message.contains('Daily limit') || e.message.contains('limit reached'))) {
        if (user.isSubscriber) {
          AppSnackbar.showWarning(
            context,
            l10n?.grammarBreakdownDailyLimitReached ?? 'Daily limit reached. Resets at midnight in your timezone.',
          );
        } else {
          showPremiumComparisonDrawer(context);
        }
        await _loadQuotaAndExists(user.langNative);
      } else {
        AppSnackbar.showError(
          context,
          l10n?.grammarBreakdownLoadError ?? 'Could not load language feature breakdown',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppSnackbar.showError(
        context,
        l10n?.grammarBreakdownLoadError ?? 'Could not load language feature breakdown',
      );
    }
  }

  void _showBreakdownDrawer(GrammarBreakdownResult result, {String? nativeLanguageCode}) {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) return;
    final expl = (widget.explanationLanguageCode ?? user.langNative).trim();
    GrammarBreakdownButton.showBreakdownDrawer(
      context,
      result,
      lemmaId: widget.lemmaId,
      nativeLanguageCode: nativeLanguageCode,
      explanationLanguageCode: expl.isEmpty ? user.langNative.trim() : expl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) {
      return const SizedBox.shrink();
    }

    if (!_quotaLoadRequested) {
      _quotaLoadRequested = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadQuotaAndExists(widget.explanationLanguageCode ?? user.langNative),
      );
    }

    final theme = Theme.of(context);
    final quotaExhausted = user.isAdmin != true &&
        _remainingToday != null &&
        _remainingToday! == 0;
    final hasCached = _cachedForThisLemma == true;
    // Only disable when quota exhausted AND no cached breakdown for this lemma+language
    final showDisabledLook = _isLoading || (quotaExhausted && !hasCached);

    return Tooltip(
      message: AppLocalizations.of(context)?.grammarBreakdownTooltip ?? 'Grammar breakdown',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _onTap,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: _isLoading
                ? SizedBox(
                    width: widget.iconSize,
                    height: widget.iconSize,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        theme.colorScheme.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  )
                : Icon(
                    widget.isExpanded ? Icons.expand_less : Icons.manage_search,
                    size: widget.iconSize,
                    color: showDisabledLook
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
          ),
        ),
      ),
    );
  }
}
