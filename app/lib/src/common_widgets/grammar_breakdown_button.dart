import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

/// Button that fetches and shows grammatical breakdown for a lemma in a popover.
/// Shown only when user is logged in. Place next to the lemma audio button.
class GrammarBreakdownButton extends StatefulWidget {
  final int lemmaId;
  /// If null, uses current user's native language from API.
  final String? explanationLanguageCode;
  final double iconSize;

  const GrammarBreakdownButton({
    super.key,
    required this.lemmaId,
    this.explanationLanguageCode,
    this.iconSize = 18.0,
  });

  /// Show the grammatical breakdown dialog. Used by [GrammarBreakdownButton] and by slidable grammar action.
  static void showBreakdownDialog(BuildContext context, List<GrammarBreakdownItem> items) {
    final theme = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          AppLocalizations.of(context)?.grammarBreakdownTitle ?? 'Grammatical breakdown',
          style: theme.textTheme.titleMedium,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: items.map((item) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, right: 8),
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
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppLocalizations.of(context)?.commonClose ?? 'Close'),
          ),
        ],
      ),
    );
  }

  @override
  State<GrammarBreakdownButton> createState() => _GrammarBreakdownButtonState();
}

class _GrammarBreakdownButtonState extends State<GrammarBreakdownButton> {
  bool _isLoading = false;

  Future<void> _onTap() async {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) {
      final l10n = AppLocalizations.of(context);
      AppSnackbar.showWarning(
        context,
        l10n?.grammarBreakdownSignInRequired ?? 'Sign in to see grammatical breakdown',
      );
      return;
    }
    if (!user.isSubscriber) {
      showPremiumComparisonDrawer(context);
      return;
    }

    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final items = await GrammarBreakdownService.getBreakdown(
        lemmaId: widget.lemmaId,
        explanationLanguageCode: widget.explanationLanguageCode ?? user.langNative,
      );
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showBreakdownDialog(items);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      final l10n = AppLocalizations.of(context);
      AppSnackbar.showError(
        context,
        l10n?.grammarBreakdownLoadError ?? 'Could not load grammatical breakdown',
      );
    }
  }

  void _showBreakdownDialog(List<GrammarBreakdownItem> items) {
    GrammarBreakdownButton.showBreakdownDialog(context, items);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final disabled = _isLoading;

    return Tooltip(
      message: AppLocalizations.of(context)?.grammarBreakdownTooltip ?? 'Grammatical breakdown',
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
                    Icons.menu_book_outlined,
                    size: widget.iconSize,
                    color: disabled
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
                        : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
          ),
        ),
      ),
    );
  }
}
