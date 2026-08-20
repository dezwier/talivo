import 'package:flutter/material.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Full-width Create CTA using the same sage wash as Learn "New Cards".
class CardsCreateCta extends StatelessWidget {
  static const Color _newCardsTint = Color(0xFF97B68A);
  static const double _height = 88;

  final VoidCallback? onPressed;

  const CardsCreateCta({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final enabled = onPressed != null;
    final foregroundColor = enabled
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.45);
    final hairline = colorScheme.outline.withValues(alpha: 0.16);
    final fillColor = enabled
        ? Color.alphaBlend(
            _newCardsTint.withValues(alpha: 0.38),
            colorScheme.surface,
          )
        : colorScheme.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(height: 1, thickness: 1, color: hairline),
          const SizedBox(height: 24),
          SizedBox(
            height: _height,
            width: double.infinity,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: fillColor,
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
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: onPressed,
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.edit, size: 24, color: foregroundColor),
                      const SizedBox(width: 10),
                      Text(
                        l10n.navCreate,
                        style: TextStyle(
                          fontSize: AppTypography.scaleFontSize(17),
                          fontWeight: FontWeight.w600,
                          color: foregroundColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Divider(height: 1, thickness: 1, color: hairline),
        ],
      ),
    );
  }
}
