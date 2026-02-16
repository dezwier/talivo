import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class DictionaryActionButtons extends StatelessWidget {
  final bool isEditing;
  final VoidCallback? onEdit;
  final VoidCallback onSave;
  final VoidCallback onCancel;
  final VoidCallback? onDelete;

  const DictionaryActionButtons({
    super.key,
    required this.isEditing,
    this.onEdit,
    required this.onSave,
    required this.onCancel,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    if (isEditing) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onSave,
            icon: const Icon(Icons.check),
            tooltip: AppLocalizations.of(context)!.commonSaveButton,
            style: IconButton.styleFrom(
              padding: const EdgeInsets.all(12),
              foregroundColor: Theme.of(context).colorScheme.primary,
            ),
          ),
          IconButton(
            onPressed: onCancel,
            icon: const Icon(Icons.close),
            tooltip: AppLocalizations.of(context)!.commonCancelButton,
            style: IconButton.styleFrom(
              padding: const EdgeInsets.all(12),
            ),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final buttonWidth = 36.0;
        final spacing = 4.0;
        final buttonCount = 2;
        final totalWidth = (buttonWidth * buttonCount) + spacing;
        final useSmallButtons = constraints.maxWidth < totalWidth && constraints.maxWidth > 0;
        final actualButtonWidth = useSmallButtons ? 32.0 : 36.0;
        final actualIconSize = useSmallButtons ? 16.0 : 18.0;

        return Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            _buildSquareIconButton(
              context,
              icon: Icons.edit,
              tooltip: AppLocalizations.of(context)!.commonEditButton,
              onPressed: onEdit,
              buttonWidth: actualButtonWidth,
              iconSize: actualIconSize,
            ),
            SizedBox(width: useSmallButtons ? 2 : 4),
            _buildSquareIconButton(
              context,
              icon: Icons.delete,
              tooltip: AppLocalizations.of(context)!.commonDeleteButton,
              onPressed: onDelete,
              buttonWidth: actualButtonWidth,
              iconSize: actualIconSize,
            ),
          ],
        );
      },
    );
  }

  Widget _buildSquareIconButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    Widget? child,
    double buttonWidth = 36,
    double iconSize = 18,
  }) {
    final disabled = onPressed == null;
    final colorScheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      waitDuration: Duration.zero,
      excludeFromSemantics: true,
      child: Opacity(
        opacity: disabled ? 0.5 : 1.0,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: buttonWidth,
              height: buttonWidth,
              decoration: BoxDecoration(
                color: disabled
                    ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
                    : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colorScheme.outline.withValues(alpha: disabled ? 0.15 : 0.2),
                  width: 1,
                ),
              ),
              child: child ??
                  Icon(
                    icon,
                    size: iconSize,
                    color: disabled
                        ? colorScheme.onSurface.withValues(alpha: 0.38)
                        : icon == Icons.delete
                            ? colorScheme.error
                            : colorScheme.onSurface,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}

