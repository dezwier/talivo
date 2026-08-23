import 'package:flutter/material.dart';

const double kExerciseNextButtonHeight = 48;

/// Shared primary next/finish action used across exercise screens.
class ExerciseNextButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;
  final IconData icon;
  final ButtonStyle? style;

  const ExerciseNextButton({
    super.key,
    required this.onPressed,
    this.label = 'Next',
    this.icon = Icons.arrow_forward,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kExerciseNextButtonHeight,
      child: FilledButton.icon(
        onPressed: onPressed,
        style: style,
        icon: Icon(icon),
        label: Text(label),
      ),
    );
  }
}
