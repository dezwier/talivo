import 'package:flutter/material.dart';

/// The outlined, dense text-field look of the create and settings forms.
InputDecoration outlinedFieldDecoration(
  BuildContext context, {
  required String labelText,
  String? hintText,
  String? counterText,
  String? errorText,
  Widget? suffixIcon,
}) {
  final colorScheme = Theme.of(context).colorScheme;
  final outlineColor = colorScheme.outline.withValues(
    alpha: Theme.of(context).brightness == Brightness.light ? 0.3 : 0.5,
  );
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    labelText: labelText,
    hintText: hintText,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    counterText: counterText,
    errorText: errorText,
    suffixIcon: suffixIcon,
    border: outline(outlineColor),
    enabledBorder: outline(outlineColor),
    disabledBorder: outline(outlineColor),
    focusedBorder: outline(colorScheme.primary, 2),
    errorBorder: outline(colorScheme.error),
    focusedErrorBorder: outline(colorScheme.error, 2),
  );
}
