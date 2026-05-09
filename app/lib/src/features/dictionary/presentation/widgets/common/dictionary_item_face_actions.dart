part of 'dictionary_item.dart';

/// Edit / Learn / Report circular action overlay shown on the card image
/// while [_DictionaryItemWidgetState._showActionOverlay] is true.
extension _DictionaryItemFaceActions on _DictionaryItemWidgetState {
  Widget _buildImageActionOverlay() {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _hideActionOverlay,
        child: Center(
          child: Builder(
            builder: (context) {
              final l10n = AppLocalizations.of(context)!;
              final theme = Theme.of(context);

              Widget circleAction({
                required bool enabled,
                required String enabledTooltip,
                required String disabledHint,
                required IconData icon,
                required Future<void> Function(BuildContext buttonContext)
                    onEnabled,
                required void Function(BuildContext buttonContext) onDisabled,
              }) {
                final iconColor = enabled
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface.withValues(alpha: 0.38);
                final tip = enabled ? enabledTooltip : disabledHint;
                return Tooltip(
                  message: tip.isNotEmpty ? tip : enabledTooltip,
                  child: Semantics(
                    button: true,
                    enabled: enabled,
                    label: tip.isNotEmpty ? tip : enabledTooltip,
                    child: Builder(
                      builder: (buttonContext) {
                        return Material(
                          color: theme.colorScheme.surface
                              .withValues(alpha: 0.94),
                          shape: const CircleBorder(),
                          elevation: 8,
                          shadowColor: Colors.black.withValues(alpha: 0.35),
                          child: InkWell(
                            onTap: () async {
                              if (enabled) {
                                await onEnabled(buttonContext);
                              } else {
                                onDisabled(buttonContext);
                              }
                            },
                            customBorder: const CircleBorder(),
                            child: SizedBox(
                              width: 52,
                              height: 52,
                              child: Opacity(
                                opacity: enabled ? 1 : 0.5,
                                child: Icon(
                                  icon,
                                  size: 24,
                                  color: iconColor,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              }

              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  circleAction(
                    enabled: widget.editEnabled,
                    enabledTooltip: l10n.commonEditButton,
                    disabledHint: widget.editDisabledMessage,
                    icon: Icons.settings_rounded,
                    onEnabled: (_) async => _onEditActionTap(),
                    onDisabled: (ctx) {
                      if (widget.editDisabledMessage.isNotEmpty) {
                        _showNeutralTooltipAbove(
                          ctx,
                          widget.editDisabledMessage,
                          duration: const Duration(seconds: 5),
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 12),
                  circleAction(
                    enabled: widget.learnEnabled,
                    enabledTooltip: l10n.learnStartLesson,
                    disabledHint: widget.learnDisabledMessage,
                    icon: Icons.school_rounded,
                    onEnabled: _onLearnActionTap,
                    onDisabled: (ctx) {
                      if (widget.learnDisabledMessage.isNotEmpty) {
                        _showNeutralTooltipAbove(
                          ctx,
                          widget.learnDisabledMessage,
                        );
                      }
                    },
                  ),
                  const SizedBox(width: 12),
                  circleAction(
                    enabled: widget.reportEnabled,
                    enabledTooltip: l10n.dictionaryLongPressReport,
                    disabledHint: widget.reportDisabledMessage,
                    icon: Icons.flag_outlined,
                    onEnabled: (_) async => _onReportActionTap(),
                    onDisabled: (ctx) {
                      if (widget.reportDisabledMessage.isNotEmpty) {
                        _showNeutralTooltipAbove(
                          ctx,
                          widget.reportDisabledMessage,
                        );
                      }
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
