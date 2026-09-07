import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/cefr_in_place_popover.dart';
import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The learning language and its three CEFR tracks, in one card.
///
/// Replaces the old per-language word counters: the profile now shows only the
/// language the user is learning, scored on vocabulary, theory, and
/// communication.
class LearningLanguageTracks extends StatefulWidget {
  const LearningLanguageTracks({
    super.key,
    required this.languageCode,
    required this.languageName,
    this.progress,
    this.isLoading = false,
    this.horizontalMargin = 0,
    this.onDeleteLanguageProgress,
  });

  final String languageCode;
  final String languageName;
  final CefrProgress? progress;
  final bool isLoading;
  final double horizontalMargin;
  final Future<bool> Function(String languageCode)? onDeleteLanguageProgress;

  @override
  State<LearningLanguageTracks> createState() => _LearningLanguageTracksState();
}

class _LearningLanguageTracksState extends State<LearningLanguageTracks> {
  bool _showDeleteAction = false;
  bool _isDeleting = false;

  void _onLongPress() {
    if (widget.onDeleteLanguageProgress == null || _isDeleting) return;
    HapticFeedback.mediumImpact();
    setState(() => _showDeleteAction = true);
  }

  void _hideDeleteAction() {
    if (!_showDeleteAction || _isDeleting) return;
    setState(() => _showDeleteAction = false);
  }

  Future<void> _onDeletePressed() async {
    final deleteProgress = widget.onDeleteLanguageProgress;
    if (deleteProgress == null || _isDeleting) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n.profileDeleteLanguageProgressTitle(widget.languageName),
        ),
        content: Text(
          l10n.profileDeleteLanguageProgressBody(widget.languageName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: Text(l10n.commonDeleteButton),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _isDeleting = true);
    final success = await deleteProgress(widget.languageCode);
    if (!mounted) return;
    setState(() {
      _isDeleting = false;
      _showDeleteAction = false;
    });
    if (success) {
      AppSnackbar.showSuccess(
        context,
        l10n.profileDeleteLanguageProgressSuccess(widget.languageName),
      );
    } else {
      AppSnackbar.showError(context, l10n.profileDeleteLanguageProgressFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tracks = widget.progress ?? CefrProgress.empty(widget.languageCode);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: widget.horizontalMargin),
      child: GestureDetector(
        onLongPress:
            widget.onDeleteLanguageProgress == null ? null : _onLongPress,
        child: CefrCardChrome(
          padding: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LanguageHeaderRow(
                      languageCode: widget.languageCode,
                      languageName: widget.languageName,
                      cefr: tracks.cefr,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: CefrSkillTrackTile(
                            track: tracks.vocabulary,
                            isLoading: widget.isLoading,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: CefrSkillTrackTile(
                            track: tracks.theory,
                            isLoading: widget.isLoading,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: CefrSkillTrackTile(
                            track: tracks.communication,
                            isLoading: widget.isLoading,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _LanguageProgressDeleteOverlay(
                visible: _showDeleteAction,
                isDeleting: _isDeleting,
                onDismiss: _hideDeleteAction,
                onDelete: _onDeletePressed,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Flag and language name, naming the three tracks below it.
class _LanguageHeaderRow extends StatelessWidget {
  const _LanguageHeaderRow({
    required this.languageCode,
    required this.languageName,
    required this.cefr,
  });

  final String languageCode;
  final String languageName;
  final OverallCefrProgress cefr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        languageCode.isEmpty
            ? const ProfileInPlacePlaceholder.circle(size: 44)
            : LanguageFlagWidget(languageCode: languageCode, size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      languageName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  CefrInPlacePopover(
                    semanticLabel: '${cefr.level ?? kCefrNoLevelLabel}. '
                        '${l10n.cefrMilestoneInfoLabel}',
                    builder: (ctx) {
                      final loc = AppLocalizations.of(ctx)!;
                      return CefrPopoverList(
                        heading: cefrMilestoneHeading(loc, cefr),
                        lines: cefrMilestoneLines(loc, cefr),
                      );
                    },
                    child: CefrLevelBadge(level: cefr.level),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                l10n.cefrTracksSubtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LanguageProgressDeleteOverlay extends StatelessWidget {
  const _LanguageProgressDeleteOverlay({
    required this.visible,
    required this.isDeleting,
    required this.onDismiss,
    required this.onDelete,
  });

  final bool visible;
  final bool isDeleting;
  final VoidCallback onDismiss;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: isDeleting ? null : onDismiss,
            child: ColoredBox(
              color: colorScheme.surface.withValues(alpha: 0.78),
              child: Center(
                child: Material(
                  color: colorScheme.errorContainer,
                  shape: const CircleBorder(),
                  elevation: visible ? 6 : 0,
                  shadowColor: Colors.black.withValues(alpha: 0.28),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: isDeleting ? null : onDelete,
                    child: Semantics(
                      button: true,
                      label: l10n.commonDeleteButton,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: isDeleting
                            ? Padding(
                                padding: const EdgeInsets.all(13),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.onErrorContainer,
                                ),
                              )
                            : Icon(
                                Icons.delete_outline_rounded,
                                color: colorScheme.error,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
