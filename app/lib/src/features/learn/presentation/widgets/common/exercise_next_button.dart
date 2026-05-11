import 'package:flutter/material.dart';

const double kExerciseNextButtonHeight = 48;

/// Shared primary next/finish action used across exercise screens.
class ExerciseNextButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;
  final IconData icon;

  const ExerciseNextButton({
    super.key,
    required this.onPressed,
    this.label = 'Next',
    this.icon = Icons.arrow_forward,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kExerciseNextButtonHeight,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }
}
