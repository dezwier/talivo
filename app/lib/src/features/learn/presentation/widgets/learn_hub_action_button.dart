import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';

/// Shared Learn / Practice / Review action used on the cards hub and Course card.
class LearnHubActionButton extends StatelessWidget {
  const LearnHubActionButton({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.count,
    this.titleTimeSuffix,
    this.tintColor,
    this.onPressed,
    this.isStarting = false,
    this.tutorialKey,
  });

  static const height = 58.0;

  /// Tint used by the cards-hub Learn scenario and the Course Learn button.
  static const learnTint = Color(0xFF97B68A);

  /// Tint used by the cards-hub Practice scenario and the Course Practice button.
  static const practiceTint = Color(0xFF9CC8DB);

  final IconData icon;
  final String title;
  final String subtitle;
  final int? count;
  final String? titleTimeSuffix;
  final Color? tintColor;
  final VoidCallback? onPressed;
  final bool isStarting;
  final Key? tutorialKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isWideScreen =
        MediaQuery.sizeOf(context).width >= AppTypography.wideScreenBreakpoint;
    final isEnabled = onPressed != null && !isStarting;
    final Color backgroundColor;
    if (!isEnabled) {
      backgroundColor = colorScheme.surfaceContainerHighest;
    } else if (tintColor == null) {
      backgroundColor = Color.alphaBlend(
        colorScheme.onSurface.withValues(
          alpha: theme.brightness == Brightness.light ? 0.12 : 0.16,
        ),
        theme.brightness == Brightness.light
            ? Colors.white
            : colorScheme.surface,
      );
    } else {
      backgroundColor = Color.alphaBlend(
        tintColor!.withValues(alpha: 0.38),
        colorScheme.surface,
      );
    }
    final foregroundColor = isEnabled
        ? colorScheme.onSurface
        : colorScheme.onSurface.withValues(alpha: 0.45);
    final labelStyle = TextStyle(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 14 : 15),
      fontWeight: FontWeight.w600,
    );
    final subtitleStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: AppTypography.scaleFontSize(isWideScreen ? 11 : 11.5),
      color: foregroundColor.withValues(alpha: 0.62),
      fontWeight: FontWeight.w400,
      height: 1.2,
    );
    final countStyle = labelStyle.copyWith(
      fontWeight: FontWeight.w500,
      color: foregroundColor.withValues(alpha: 0.55),
    );
    final titleStyle = labelStyle.copyWith(color: foregroundColor);
    final titleTimeStyle = titleStyle.copyWith(
      fontWeight: FontWeight.w500,
      color: foregroundColor.withValues(alpha: 0.55),
    );

    return RepaintBoundary(
      key: tutorialKey,
      child: SizedBox(
        height: height,
        width: double.infinity,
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
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ElevatedButton(
            onPressed: isStarting ? null : onPressed,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(double.infinity, height),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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
            child: isStarting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(foregroundColor),
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(icon, size: 20, color: foregroundColor),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                            text: title, style: titleStyle),
                                        if (titleTimeSuffix != null)
                                          TextSpan(
                                            text: ' $titleTimeSuffix',
                                            style: titleTimeStyle,
                                          ),
                                      ],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (count != null) ...[
                                  const SizedBox(width: 6),
                                  Text(count.toString(), style: countStyle),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: subtitleStyle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
