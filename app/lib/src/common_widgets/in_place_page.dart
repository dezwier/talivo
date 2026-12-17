import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';

/// A page shown inside the current screen, over its content, the way a lesson is (no route
/// sliding in from the right): a bar with a back arrow and [title], then [child]. The back arrow
/// and a swipe from the left edge close it ([onClose]). The screen keeps its content painted
/// underneath, in the same [Stack].
class InPlacePage extends StatelessWidget {
  const InPlacePage({super.key, required this.title, required this.onClose, required this.child});

  final String title;
  final VoidCallback onClose;
  final Widget child;

  static const backKey = 'in-place-page-back';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return overlayDismissScope(
      enabled: true,
      onDismiss: onClose,
      child: Material(
        color: theme.colorScheme.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  IconButton(
                    key: const ValueKey<String>(backKey),
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: onClose,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}
