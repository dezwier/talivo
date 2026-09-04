import 'package:flutter/material.dart';

/// Screen title with the brand word for that screen trailing it, as in
/// "Cards · Vocabulary".
///
/// The brand word names the CEFR track the screen feeds, so it is set a weight
/// and a tone below the screen name: it labels the tab rather than competing
/// with it.
class ScreenTitleText extends StatelessWidget {
  const ScreenTitleText({
    super.key,
    required this.title,
    this.brand,
    this.onDark = false,
  });

  /// Separator drawn between the screen name and the brand word.
  static const separator = ' · ';

  final String title;

  /// Omitted on sub-screens, which carry their own title.
  final String? brand;

  /// Light-on-dark styling for the home [TopAppBar] gradient.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleColor = onDark ? Colors.white : null;
    final brandColor = onDark
        ? Colors.white.withValues(alpha: 0.72)
        : theme.colorScheme.onSurface.withValues(alpha: 0.65);
    final style = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: titleColor,
    );
    if (brand == null) {
      return Text(
        title,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: onDark ? TextAlign.center : TextAlign.start,
      );
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: title),
          TextSpan(
            text: '$separator$brand',
            style: TextStyle(
              fontWeight: FontWeight.w500,
              color: brandColor,
            ),
          ),
        ],
      ),
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: onDark ? TextAlign.center : TextAlign.start,
    );
  }
}
