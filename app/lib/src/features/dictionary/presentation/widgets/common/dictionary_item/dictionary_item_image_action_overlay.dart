import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Edit / Learn / Report circular action overlay on a dictionary card image.
class DictionaryItemImageActionOverlay extends StatelessWidget {
  static const Key editActionKey = ValueKey<String>(
    'dictionary_item_action_edit',
  );
  static const Key learnActionKey = ValueKey<String>(
    'dictionary_item_action_learn',
  );
  static const Key reportActionKey = ValueKey<String>(
    'dictionary_item_action_report',
  );

  final VoidCallback onDismiss;
  final bool editEnabled;
  final String editDisabledMessage;
  final Future<void> Function(BuildContext) onEdit;
  final void Function(BuildContext) onEditDisabled;
  final bool learnEnabled;
  final String learnDisabledMessage;
  final Future<void> Function(BuildContext) onLearn;
  final void Function(BuildContext) onLearnDisabled;
  final bool reportEnabled;
  final String reportDisabledMessage;
  final Future<void> Function(BuildContext) onReport;
  final void Function(BuildContext) onReportDisabled;

  const DictionaryItemImageActionOverlay({
    super.key,
    required this.onDismiss,
    required this.editEnabled,
    required this.editDisabledMessage,
    required this.onEdit,
    required this.onEditDisabled,
    required this.learnEnabled,
    required this.learnDisabledMessage,
    required this.onLearn,
    required this.onLearnDisabled,
    required this.reportEnabled,
    required this.reportDisabledMessage,
    required this.onReport,
    required this.onReportDisabled,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onDismiss,
        child: Center(
          child: Builder(
            builder: (context) {
              final l10n = AppLocalizations.of(context)!;
              final theme = Theme.of(context);

              Widget circleAction({
                required Key key,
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
                  key: key,
                  message: tip.isNotEmpty ? tip : enabledTooltip,
                  // Don't compete with the button's own long-press action.
                  triggerMode: TooltipTriggerMode.manual,
                  child: Semantics(
                    button: true,
                    enabled: enabled,
                    label: tip.isNotEmpty ? tip : enabledTooltip,
                    child: Builder(
                      builder: (buttonContext) {
                        Future<void> activate() async {
                          if (enabled) {
                            await onEnabled(buttonContext);
                          } else {
                            onDisabled(buttonContext);
                          }
                        }

                        return Material(
                          color:
                              theme.colorScheme.surface.withValues(alpha: 0.94),
                          shape: const CircleBorder(),
                          elevation: 8,
                          shadowColor: Colors.black.withValues(alpha: 0.35),
                          child: InkWell(
                            onTap: activate,
                            onLongPress: activate,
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
                    key: editActionKey,
                    enabled: editEnabled,
                    enabledTooltip: l10n.commonEditButton,
                    disabledHint: editDisabledMessage,
                    icon: Icons.settings_rounded,
                    onEnabled: onEdit,
                    onDisabled: onEditDisabled,
                  ),
                  const SizedBox(width: 12),
                  circleAction(
                    key: learnActionKey,
                    enabled: learnEnabled,
                    enabledTooltip: l10n.learnStartLesson,
                    disabledHint: learnDisabledMessage,
                    icon: Icons.school_rounded,
                    onEnabled: onLearn,
                    onDisabled: onLearnDisabled,
                  ),
                  const SizedBox(width: 12),
                  circleAction(
                    key: reportActionKey,
                    enabled: reportEnabled,
                    enabledTooltip: l10n.dictionaryLongPressReport,
                    disabledHint: reportDisabledMessage,
                    icon: Icons.flag_outlined,
                    onEnabled: onReport,
                    onDisabled: onReportDisabled,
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
