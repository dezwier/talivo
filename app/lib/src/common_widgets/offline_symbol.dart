import 'package:flutter/material.dart';

import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The app bar's symbol while there is no connection, in the bell's place; a tap shows, in place,
/// what works without a connection and what does not.
class OfflineSymbol extends StatelessWidget {
  const OfflineSymbol({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme.bodyMedium!.copyWith(color: scheme.onInverseSurface, height: 1.35);
    // The text's paragraphs: the title, what works, what does not.
    final parts = AppLocalizations.of(context)!.offlineInfo.split('\n\n');
    InlineSpan line(IconData icon, Color color, String body) => TextSpan(
          children: [
            const TextSpan(text: '\n\n'),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Icon(icon, size: 18, color: color),
              ),
            ),
            TextSpan(text: body),
          ],
        );
    return Tooltip(
      richMessage: TextSpan(
        style: text,
        children: [
          TextSpan(text: parts.first, style: const TextStyle(fontWeight: FontWeight.w700)),
          if (parts.length > 1) line(Icons.check_circle_rounded, Colors.greenAccent.shade400, parts[1]),
          if (parts.length > 2) line(Icons.do_not_disturb_on_rounded, Colors.orangeAccent.shade200, parts[2]),
        ],
      ),
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 12),
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      verticalOffset: 28,
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 20, offset: const Offset(0, 8)),
        ],
      ),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Center(child: Icon(Icons.wifi_off_rounded, color: scheme.onSurface)),
      ),
    );
  }
}
