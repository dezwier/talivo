import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';

/// A trophy drawn from its layers: the cup of its category and period, its subject's emblem on
/// the cup's medallion and its language's flag in the plinth's window, so one set of cups serves
/// every subject and language. The art and where its medallion and window are come from
/// tool/trophies/generate.py: [_layouts] is that script's printed layout.
class TrophyArt extends StatelessWidget {
  const TrophyArt({
    super.key,
    required this.category,
    required this.periodType,
    required this.subject,
    required this.languageCode,
    required this.height,
    this.trimmed = false,
  });

  TrophyArt.of(Trophy trophy, {super.key, required this.height, this.trimmed = false})
      : category = trophy.category,
        periodType = trophy.periodType,
        subject = trophy.subject,
        languageCode = trophy.languageCode;

  /// "learn" | "graduate".
  final String category;

  /// "week" | "month" | "year".
  final String periodType;

  /// "symbols" | "words" | "rules".
  final String subject;

  /// Null or empty: a trophy across all languages, shown with a globe.
  final String? languageCode;
  final double height;

  /// Without the empty margin the cup images carry (a smaller cup has more of it): [height] is
  /// then the cup's own height, and its glow spills over the edges. For cups set side by side.
  final bool trimmed;

  /// Width over height of every cup image.
  static const aspectRatio = 1000 / 1200;

  static const _folder = 'assets/images/trophies';

  static String cupAsset(String category, String periodType) => '$_folder/${category}_$periodType.png';

  static String emblemAsset(String subject, String category) => '$_folder/emblem_${subject}_$category.png';

  /// The cups drawn in layers; any other category (the legacy "write") is one finished image.
  static bool isLayered(String category) => category == 'learn' || category == 'graduate';

  // Left, top, width and height as parts of the image's width and height.
  static const _layouts = <String, ({Rect emblem, Rect flag})>{
    'week': (emblem: Rect.fromLTWH(0.4274, 0.4714, 0.1452, 0.121), flag: Rect.fromLTWH(0.4339, 0.8521, 0.1323, 0.0735)),
    'month': (emblem: Rect.fromLTWH(0.4181, 0.416, 0.1638, 0.1365), flag: Rect.fromLTWH(0.4221, 0.8058, 0.1558, 0.0866)),
    'year': (emblem: Rect.fromLTWH(0.4261, 0.4301, 0.1478, 0.1232), flag: Rect.fromLTWH(0.425, 0.7883, 0.15, 0.0833)),
  };

  // Where the cup itself is in its image (both categories of a period), as parts of the image.
  static const _cups = <String, Rect>{
    'week': Rect.fromLTWH(0.19, 0.31, 0.62, 0.68),
    'month': Rect.fromLTWH(0.09, 0.10, 0.82, 0.89),
    'year': Rect.fromLTWH(0.04, 0.03, 0.93, 0.96),
  };

  Rect? get _trim => trimmed && isLayered(category) ? _cups[periodType] : null;

  /// The size this cup takes at [height].
  static Size sizeOf(String category, String periodType, double height, {bool trimmed = false}) {
    final trim = trimmed && isLayered(category) ? _cups[periodType] : null;
    if (trim == null) return Size(height * aspectRatio, height);
    final full = height / trim.height;
    return Size(full * aspectRatio * trim.width, height);
  }

  @override
  Widget build(BuildContext context) {
    final trim = _trim;
    // Scaled as one when there is less room than [height] asks for, so the emblem and the flag
    // stay on the cup.
    if (trim == null) return FittedBox(fit: BoxFit.contain, child: _image(context, height));
    final full = height / trim.height;
    final fullWidth = full * aspectRatio;
    return SizedBox(
      width: fullWidth * trim.width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -trim.left * fullWidth,
            top: -trim.top * full,
            child: _image(context, full),
          ),
        ],
      ),
    );
  }

  /// The whole image, [height] tall, with its emblem and flag.
  Widget _image(BuildContext context, double height) {
    final width = height * aspectRatio;
    final layout = _layouts[periodType];
    final cup = Image.asset(
      cupAsset(category, periodType),
      width: width,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Icon(
        Icons.emoji_events_outlined,
        size: width,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
    if (layout == null || !isLayered(category)) {
      return SizedBox(width: width, height: height, child: cup);
    }
    Rect place(Rect part) =>
        Rect.fromLTWH(part.left * width, part.top * height, part.width * width, part.height * height);
    final flag = place(layout.flag);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          cup,
          Positioned.fromRect(
            rect: place(layout.emblem),
            child: Image.asset(
              emblemAsset(subject, category),
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
          Positioned.fromRect(
            rect: flag,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(flag.height * 0.08),
              child: _TrophyFlag(languageCode: languageCode, height: flag.height),
            ),
          ),
        ],
      ),
    );
  }
}

/// What fills the plinth's window: the language's flag edge to edge, its emblem whole (an ancient
/// or fictional language has an object, not a flag), or a globe for all languages.
class _TrophyFlag extends StatelessWidget {
  const _TrophyFlag({required this.languageCode, required this.height});

  final String? languageCode;
  final double height;

  @override
  Widget build(BuildContext context) {
    final code = languageCode?.toLowerCase();
    final asset = code == null || code.isEmpty ? null : languageFlagAsset(code);
    if (asset == null) {
      return Center(
        child: Icon(
          code == null || code.isEmpty ? Icons.public : Icons.language,
          size: height * 0.86,
          color: Colors.white.withValues(alpha: 0.85),
        ),
      );
    }
    return Image.asset(
      asset,
      fit: isLanguageEmblem(code) ? BoxFit.contain : BoxFit.cover,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }
}
