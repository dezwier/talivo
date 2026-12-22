import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';

/// Unfolds a lemma's language-feature breakdown under it, next to the audio
/// button. Shown only when signed in and the server has the breakdown: the app
/// never has one made.
class GrammarBreakdownButton extends StatefulWidget {
  final int lemmaId;
  final double iconSize;
  final bool isExpanded;

  /// Called with the breakdown to unfold, or null to fold it.
  final void Function(GrammarBreakdownResult?) onToggleExpand;

  const GrammarBreakdownButton({
    super.key,
    required this.lemmaId,
    required this.onToggleExpand,
    this.iconSize = 18.0,
    this.isExpanded = false,
  });

  @override
  State<GrammarBreakdownButton> createState() => _GrammarBreakdownButtonState();
}

class _GrammarBreakdownButtonState extends State<GrammarBreakdownButton> {
  bool _isLoading = false;
  bool _exists = false;

  /// Lemma and native language [_exists] was asked for.
  (int, String)? _askedFor;

  Future<void> _loadExists((int, String) key) async {
    final exists = await GrammarBreakdownService.exists(
      lemmaId: key.$1,
      explanationLanguageCode: key.$2,
    );
    if (!mounted || _askedFor != key) return;
    setState(() => _exists = exists);
  }

  Future<void> _onTap() async {
    if (widget.isExpanded) {
      widget.onToggleExpand(null);
      return;
    }
    final user = context.read<AuthProvider>().currentUser;
    if (user == null || _isLoading) return;
    final lemmaId = widget.lemmaId;
    setState(() => _isLoading = true);
    try {
      final result = await GrammarBreakdownService.getBreakdown(
        lemmaId: lemmaId,
        explanationLanguageCode: user.langNative,
        userId: user.id,
      );
      if (!mounted || lemmaId != widget.lemmaId) return;
      if (result.breakdown.isEmpty) {
        setState(() => _exists = false);
      } else {
        widget.onToggleExpand(result);
      }
    } catch (_) {
      if (!mounted) return;
      AppSnackbar.showError(
        context,
        AppLocalizations.of(context)?.grammarBreakdownLoadError ?? 'Could not load language feature breakdown',
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    if (user == null) return const SizedBox.shrink();

    final key = (widget.lemmaId, user.langNative);
    if (_askedFor != key) {
      _askedFor = key;
      _exists = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadExists(key));
    }
    if (!_exists && !widget.isExpanded) return const SizedBox.shrink();

    final color = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7);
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
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  )
                : Icon(
                    widget.isExpanded ? Icons.expand_less : Icons.manage_search,
                    size: widget.iconSize,
                    color: color,
                  ),
          ),
        ),
      ),
    );
  }
}
