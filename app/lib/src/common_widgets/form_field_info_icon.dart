import 'package:flutter/material.dart';

/// Subtle help icon for [InputDecoration.suffixIcon]. Tap shows a compact
/// Material tooltip (no dialogs). Uses a plain [Icon] child so tap handling
/// is not stolen by [IconButton].
class FormFieldInfoIcon extends StatelessWidget {
  /// Use on [InputDecoration.suffixIconConstraints] so help icons line up
  /// across caption and advanced fields.
  static const BoxConstraints kSuffixAlignConstraints = BoxConstraints(
    minHeight: 40,
    maxHeight: 40,
  );

  final String message;

  const FormFieldInfoIcon({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final subtle =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.30);
    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      waitDuration: Duration.zero,
      showDuration: const Duration(seconds: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      margin: const EdgeInsets.symmetric(horizontal: 8),
      verticalOffset: 28,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Center(
          child: Icon(
            Icons.help_outline_rounded,
            size: 17,
            color: subtle,
          ),
        ),
      ),
    );
  }
}
