import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The learning language and its three CEFR tracks.
///
/// Replaces the old per-language word counters: the profile now shows only the
/// language the user is learning, scored on vocabulary, theory, and
/// communication.
class LearningLanguageTracks extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final tracks = progress ?? CefrProgress.empty(languageCode);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _LearningLanguageHeader(
            languageCode: languageCode,
            languageName: languageName,
            isLoading: isLoading,
            onDeleteLanguageProgress:
                isLoading ? null : onDeleteLanguageProgress,
          ),
          const SizedBox(height: 8),
          CefrProgressTrackCard(track: tracks.vocabulary, isLoading: isLoading),
          const SizedBox(height: 8),
          CefrProgressTrackCard(track: tracks.theory, isLoading: isLoading),
          const SizedBox(height: 8),
          CefrProgressTrackCard(
            track: tracks.communication,
            isLoading: isLoading,
          ),
        ],
      ),
    );
  }
}

class _LearningLanguageHeader extends StatefulWidget {
  const _LearningLanguageHeader({
    required this.languageCode,
    required this.languageName,
    required this.isLoading,
    this.onDeleteLanguageProgress,
  });

  final String languageCode;
  final String languageName;
  final bool isLoading;
  final Future<bool> Function(String languageCode)? onDeleteLanguageProgress;

  @override
  State<_LearningLanguageHeader> createState() =>
      _LearningLanguageHeaderState();
}

class _LearningLanguageHeaderState extends State<_LearningLanguageHeader> {
  bool _showDeleteAction = false;
  bool _isDeleting = false;
  Timer? _hideTimer;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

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
      AppSnackbar.showError(
        context,
        l10n.profileDeleteLanguageProgressFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return GestureDetector(
      onLongPress:
          widget.onDeleteLanguageProgress == null ? null : _onLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.2),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 60,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      widget.languageCode.isEmpty
                          ? const ProfileInPlacePlaceholder.circle(size: 40)
                          : LanguageFlagWidget(
                              languageCode: widget.languageCode,
                              size: 40,
                            ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.languageName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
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
      ),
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
                        width: 44,
                        height: 44,
                        child: isDeleting
                            ? Padding(
                                padding: const EdgeInsets.all(11),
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
