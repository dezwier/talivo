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
    this.inTopBar = false,
  });

  /// Separator drawn between the screen name and the brand word.
  static const separator = ' · ';

  final String title;

  /// Omitted on sub-screens, which carry their own title.
  final String? brand;

  /// In the home [TopAppBar]: centred there.
  final bool inTopBar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brandColor = theme.colorScheme.onSurface.withValues(alpha: 0.65);
    final style = theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);
    if (brand == null) {
      return Text(
        title,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: inTopBar ? TextAlign.center : TextAlign.start,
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
      textAlign: inTopBar ? TextAlign.center : TextAlign.start,
    );
  }
}
