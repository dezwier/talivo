import 'package:flutter/material.dart';

/// The outlines of the card editor's fields.
OutlineInputBorder editConceptInputBorder(BuildContext context) {
  final light = Theme.of(context).brightness == Brightness.light;
  final outline = Theme.of(context).colorScheme.outline;
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(
      color: light
          ? outline.withValues(alpha: 0.3)
          : outline.withValues(alpha: 0.5),
    ),
  );
}

OutlineInputBorder editConceptFocusedInputBorder(BuildContext context) {
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(
      color: Theme.of(context).colorScheme.primary,
      width: 2,
    ),
  );
}
