import 'package:flutter/material.dart';

/// Shared soft pulse used by catalog and course loading skeletons. No spinner.
class LearnPulsingPlaceholder extends StatefulWidget {
  const LearnPulsingPlaceholder({
    super.key,
    required this.builder,
  });

  final Widget Function(BuildContext context, Color fill) builder;

  @override
  State<LearnPulsingPlaceholder> createState() =>
      _LearnPulsingPlaceholderState();
}

class _LearnPulsingPlaceholderState extends State<LearnPulsingPlaceholder>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _appearController;
  late final Animation<double> _pulse;
  late final Animation<double> _appear;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _appearController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..forward();
    _pulse = CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut);
    _appear = CurvedAnimation(
      parent: _appearController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _appearController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return FadeTransition(
      opacity: _appear,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) {
            final fill = colorScheme.onSurface.withValues(
              alpha: 0.055 + (_pulse.value * 0.07),
            );
            return ExcludeSemantics(
              child: widget.builder(context, fill),
            );
          },
        ),
      ),
    );
  }
}

Widget learnPlaceholderBone(
  Color fill, {
  double? width,
  required double height,
  double? radius,
}) {
  return Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(radius ?? height / 2),
    ),
  );
}
