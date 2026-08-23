import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';

class CourseHeaderActionButton extends StatelessWidget {
  const CourseHeaderActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return HeaderChipButton(
      icon: icon,
      label: label,
      onPressed: onPressed,
      iconColor: iconColor,
    );
  }
}
