import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Create button under the card slots: "Create card" or "Create cards" for [slotCount],
/// a spinner while [busy], disabled while busy or offline.
class CreateCardsButton extends StatelessWidget {
  const CreateCardsButton({
    super.key,
    required this.slotCount,
    required this.busy,
    required this.onPressed,
  });

  final int slotCount;
  final bool busy;
  final VoidCallback onPressed;

  static const double _height = 48;
  static const Color _newLessonGreen = Color(0xFF97B68A);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label =
        slotCount > 1 ? l10n.createCardsButton : l10n.createCardButton;
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final enabled = !busy && isOnline;
    final colorScheme = Theme.of(context).colorScheme;
    final backgroundColor = enabled
        ? Color.alphaBlend(
            _newLessonGreen.withValues(alpha: 0.38),
            colorScheme.surface,
          )
        : colorScheme.surfaceContainerHighest;
    final foregroundColor = enabled
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.45);
    return SizedBox(
      width: double.infinity,
      height: _height,
      child: Container(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.2),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 14,
              spreadRadius: 0.5,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ElevatedButton(
          onPressed: enabled ? onPressed : null,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, _height),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(10)),
            ),
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor,
            disabledForegroundColor: foregroundColor,
            disabledBackgroundColor: backgroundColor,
            elevation: 0,
            shadowColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
          ),
          child: busy
              ? SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(foregroundColor),
                  ),
                )
              : Text(
                  label,
                  style: TextStyle(
                    fontSize: AppTypography.scaleFontSize(16),
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    );
  }
}
