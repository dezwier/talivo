import 'package:flutter/material.dart';

/// The collapsed back's text fades out over its last 40 px, onto the card's
/// glow (a mask, not a band of surface colour). Always a mask, fully opaque
/// when not [enabled], so expanding never remounts the face.
class DictionaryItemBottomFade extends StatelessWidget {
  const DictionaryItemBottomFade({
    super.key,
    required this.enabled,
    required this.child,
  });

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.black,
          Colors.black,
          enabled ? const Color(0x05000000) : Colors.black,
        ],
        stops: [
          0,
          bounds.height > 0
              ? ((bounds.height - 40) / bounds.height).clamp(0.0, 1.0)
              : 0,
          1,
        ],
      ).createShader(bounds),
      child: child,
    );
  }
}
