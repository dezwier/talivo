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
  });

  /// Separator drawn between the screen name and the brand word.
  static const separator = ' · ';

  final String title;

  /// Omitted on sub-screens, which carry their own title.
  final String? brand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    if (brand == null) {
      return Text(
        title,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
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
              // Lowest alpha that still clears 4.5:1 on both backgrounds: the
              // word is secondary, but it is 16px body-weight text, not a
              // caption that may fade further.
              color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
      style: style,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
