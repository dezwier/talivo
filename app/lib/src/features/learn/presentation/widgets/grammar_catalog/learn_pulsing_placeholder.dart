import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// Shared soft pulse used by hub loading skeletons. No spinner.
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
            final fill = learnPulseFillColor(colorScheme, _pulse.value);
            return ExcludeSemantics(
              child: widget.builder(context, fill),
            );
          },
        ),
      ),
    );
  }
}

Color learnPulseFillColor(ColorScheme scheme, double pulse) {
  return scheme.onSurface.withValues(alpha: 0.055 + (pulse * 0.07));
}

/// One shared pulse for in-place hub bones so each field does not own a ticker.
class LearnPulseScope extends StatefulWidget {
  const LearnPulseScope({super.key, required this.child});

  final Widget child;

  @override
  State<LearnPulseScope> createState() => _LearnPulseScopeState();
}

class _LearnPulseScopeState extends State<LearnPulseScope>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pulse = CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        return LearnPulseFill(
          fill: learnPulseFillColor(scheme, _pulse.value),
          pulse: _pulse.value,
          child: child!,
        );
      },
      child: widget.child,
    );
  }
}

class LearnPulseFill extends InheritedWidget {
  const LearnPulseFill({
    super.key,
    required this.fill,
    required this.pulse,
    required super.child,
  });

  final Color fill;
  final double pulse;

  static LearnPulseFill? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<LearnPulseFill>();
  }

  @override
  bool updateShouldNotify(LearnPulseFill oldWidget) {
    return fill != oldWidget.fill || pulse != oldWidget.pulse;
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

/// Surface card matching [LearnHubTileChrome] so skeletons share hub silhouette.
Widget pulsingHubCard({
  required ColorScheme scheme,
  required Widget child,
  double? height,
  EdgeInsetsGeometry padding = const EdgeInsets.all(16),
}) {
  final radius = BorderRadius.circular(LearnHubTileChrome.radius);
  Widget content = Padding(padding: padding, child: child);
  if (height != null) {
    content = SizedBox(height: height, width: double.infinity, child: content);
  } else {
    content = SizedBox(width: double.infinity, child: content);
  }
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
      color: scheme.surface,
      border: Border.all(
        color: LearnHubTileChrome.outline(scheme, enabled: true),
      ),
      boxShadow: LearnHubTileChrome.shadow,
    ),
    child: ClipRRect(
      borderRadius: radius,
      child: content,
    ),
  );
}
