import 'dart:async' show unawaited;

import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/dictionary/data/grammar_breakdown_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Wraps displayed grammar breakdown: admins can long-press to open a sheet with a regenerate action.
class GrammarBreakdownAdminLongPressShell extends StatefulWidget {
  const GrammarBreakdownAdminLongPressShell({
    super.key,
    required this.isAdmin,
    required this.lemmaId,
    required this.explanationLanguageCode,
    required this.userId,
    required this.child,
    required this.onRegenerated,
    this.onAfterRegenerated,
  });

  final bool isAdmin;
  final int lemmaId;
  final String explanationLanguageCode;
  final int userId;
  final Widget child;
  final void Function(GrammarBreakdownResult result) onRegenerated;
  final Future<void> Function()? onAfterRegenerated;

  @override
  State<GrammarBreakdownAdminLongPressShell> createState() =>
      _GrammarBreakdownAdminLongPressShellState();
}

class _GrammarBreakdownAdminLongPressShellState
    extends State<GrammarBreakdownAdminLongPressShell> {
  bool _regenerating = false;

  bool get _active =>
      widget.isAdmin && widget.lemmaId > 0 && widget.explanationLanguageCode.isNotEmpty;

  Future<void> _regenerate() async {
    final l10n = AppLocalizations.of(context);
    final loadErrorText = l10n?.grammarBreakdownLoadError ??
        'Could not load language feature breakdown';
    final limitText = l10n?.grammarBreakdownDailyLimitReached ??
        'Daily limit reached. Resets at midnight in your timezone.';

    setState(() => _regenerating = true);
    try {
      final result = await GrammarBreakdownService.getBreakdown(
        lemmaId: widget.lemmaId,
        explanationLanguageCode: widget.explanationLanguageCode,
        userId: widget.userId,
        forceRefresh: true,
      );
      if (!mounted) return;
      widget.onRegenerated(result);
      final after = widget.onAfterRegenerated;
      if (after != null) {
        unawaited(after());
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      final msg = e.message.toLowerCase();
      if (msg.contains('limit') || e.statusCode == 403) {
        AppSnackbar.showError(context, limitText);
      } else {
        AppSnackbar.showError(context, loadErrorText);
      }
    } catch (_) {
      if (mounted) AppSnackbar.showError(context, loadErrorText);
    } finally {
      if (mounted) setState(() => _regenerating = false);
    }
  }

  Future<void> _openRegenerateSheet() async {
    if (!_active || _regenerating) return;
    HapticFeedback.mediumImpact();
    final l10n = AppLocalizations.of(context);
    final title = l10n?.grammarBreakdownAdminRegenerateSheetTitle ??
        'Regenerate language feature breakdown';
    final body = l10n?.grammarBreakdownAdminRegenerateSheetBody ??
        'Fetches a new breakdown from the server. Admin accounts are not limited by the daily quota.';
    final buttonLabel =
        l10n?.grammarBreakdownAdminRegenerateButton ?? 'Regenerate';

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) unawaited(_regenerate());
                    });
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(buttonLabel),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) {
      return widget.child;
    }

    return Stack(
      children: [
        GestureDetector(
          onLongPress: _openRegenerateSheet,
          behavior: HitTestBehavior.deferToChild,
          child: widget.child,
        ),
        if (_regenerating)
          Positioned.fill(
            child: AbsorbPointer(
              child: ColoredBox(
                color:
                    Theme.of(context).colorScheme.surface.withValues(alpha: 0.55),
                child: const Center(
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
