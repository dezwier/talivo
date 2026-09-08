import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_pulsing_placeholder.dart';

/// Replaces a single text run with a pulsing bone sized to that run.
class HubInPlaceText extends StatelessWidget {
  const HubInPlaceText({
    super.key,
    required this.loading,
    required this.text,
    this.style,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.textAlign,
  });

  final bool loading;
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: maxLines != 1,
    );
    if (!loading) return label;

    final scopedFill = LearnPulseFill.maybeOf(context)?.fill;
    Widget bone(Color fill) {
      return ExcludeSemantics(
        child: Stack(
          children: [
            Opacity(opacity: 0, child: label),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (scopedFill != null) return bone(scopedFill);
    return LearnPulsingPlaceholder(
      builder: (context, fill) => bone(fill),
    );
  }
}

/// Pulsing capsule that keeps a hub button's size while a lesson is prepared.
class HubInPlaceButtonLoader extends StatelessWidget {
  const HubInPlaceButtonLoader({
    super.key,
    this.width = 72,
    this.height = 10,
    this.color,
  });

  static const keyName = 'hub-in-place-button-loader';

  final double width;
  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scoped = LearnPulseFill.maybeOf(context);
    Widget bone(double pulse) {
      final fill = color == null
          ? (scoped?.fill ??
              learnPulseFillColor(Theme.of(context).colorScheme, pulse))
          : color!.withValues(alpha: 0.28 + (pulse * 0.30));
      return learnPlaceholderBone(fill, width: width, height: height);
    }

    final content = scoped != null
        ? bone(scoped.pulse)
        : LearnPulsingPlaceholder(
            builder: (context, fill) {
              final pulse = ((fill.a - 0.055) / 0.07).clamp(0.0, 1.0);
              return bone(pulse);
            },
          );
    return ExcludeSemantics(
      child: SizedBox(
        key: const ValueKey<String>(keyName),
        height: height < 16 ? 16 : height,
        child: Center(child: content),
      ),
    );
  }
}
