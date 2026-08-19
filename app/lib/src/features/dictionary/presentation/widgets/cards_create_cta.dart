import 'package:flutter/material.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Full-width sage Create CTA with a dark, nearly-flat green fill.
class CardsCreateCta extends StatelessWidget {
  static const Color _sage = Color(0xFF4E7344);
  static const Color _sageDark = Color(0xFF45683C);
  static const double _height = 88;

  final VoidCallback? onPressed;

  const CardsCreateCta({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final enabled = onPressed != null;
    final foregroundColor = enabled
        ? const Color(0xFFF4F7F1)
        : colorScheme.onSurface.withValues(alpha: 0.45);
    final hairline = colorScheme.outline.withValues(alpha: 0.16);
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
                borderRadius: BorderRadius.circular(10),
                gradient: enabled
                    ? const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [_sage, _sageDark],
                      )
                    : null,
                color: enabled ? null : colorScheme.surfaceContainerHighest,
                border: Border.all(
                  color: colorScheme.outline.withValues(alpha: 0.16),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 8,
                    spreadRadius: 0,
                    offset: const Offset(0, 3),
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
