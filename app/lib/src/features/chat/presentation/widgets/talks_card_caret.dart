import 'package:flutter/material.dart';

import 'package:archipelago/src/features/chat/presentation/widgets/chat_style.dart';

/// Chevron disc in the corner of a photo-backed talk card.
///
/// A white disc with a green chevron suits the light theme, but on a dark one
/// it is a bright dot in the corner of every card. Dark mode drops to a
/// neutral grey disc with a dark chevron, which still separates from the dark
/// foot of the card gradient without drawing the eye.
class TalksCardCaret extends StatelessWidget {
  const TalksCardCaret({
    super.key,
    required this.size,
    required this.iconSize,
  });

  final double size;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = scheme.brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? scheme.outline : Colors.white,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.chevron_right_rounded,
        color: isDark ? scheme.surface : ChatStyle.greenDeep,
        size: iconSize,
      ),
    );
  }
}
