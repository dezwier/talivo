import 'package:flutter/material.dart';

/// Shared "no content" placeholder for cloze-style exercises (e.g. missing image or phrase).
Widget buildExerciseUnavailablePlaceholder(
  BuildContext context, {
  required IconData icon,
  required String message,
  required VoidCallback onSkip,
}) {
  return Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          icon,
          size: 64,
          color:
              Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
        ),
        const SizedBox(height: 16),
        Text(message, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: onSkip,
          child: const Text('Skip'),
        ),
      ],
    ),
  );
}
