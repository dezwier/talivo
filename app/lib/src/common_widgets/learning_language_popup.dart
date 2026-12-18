import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/language_menu_section_header.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

/// The learning-language picker of the bottom bar's flag: over a blurred screen a panel grows
/// out of the flag ([anchor], global; without one, out of the bottom right corner) with every
/// language as a flag and its name, the user's own first (same sections and order as the
/// top bar's menu), and the flag turns into a close button. Returns the code picked, or null.
Future<String?> showLearningLanguagePopup(
  BuildContext context, {
  Rect? anchor,
  required List<Language> languages,
  String? selectedCode,
  Map<String, LanguageLearningSortMetrics>? sortMetrics,
}) {
  final items = buildLearningLanguageOrderedItems(
    languages: languages,
    sortMetrics: sortMetrics,
    displayName: (l) => getLanguageDisplayName(context, l),
  );
  HapticFeedback.selectionClick();
  return Navigator.of(context).push<String>(
    PageRouteBuilder<String>(
      opaque: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, animation, __) => LearningLanguagePopup(
        animation: animation,
        anchor: anchor,
        items: items,
        selectedCode: selectedCode,
      ),
    ),
  );
}

class LearningLanguagePopup extends StatelessWidget {
  const LearningLanguagePopup({
    super.key,
    required this.animation,
    required this.items,
    this.anchor,
    this.selectedCode,
  });

  static const popupKey = 'learning-language-popup';
  static const closeKey = 'learning-language-popup-close';

  static String flagKey(String code) => 'learning-language-$code';

  /// Below this blur radius the screen behind is only dimmed (see the barrier's builder).
  static const _minBlurSigma = 2.0;

  final Animation<double> animation;
  final Rect? anchor;

  /// [Language]s and [LearningLanguageSectionHeader]s, in order.
  final List<LearningLanguageOrderedItem> items;
  final String? selectedCode;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screen = media.size;
    final anchor = this.anchor;
    // The panel ends just above the close button (or the bottom inset without an anchor).
    final bottom = anchor != null
        ? screen.height - (anchor.center.dy - 24) + 10
        : media.padding.bottom + 16;
    final maxHeight = math.max(200.0, screen.height - bottom - media.padding.top - 24);
    final grow = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    // The panel grows from the flag's side of its bottom edge.
    final originX = anchor == null
        ? 1.0
        : ((anchor.center.dx - 12) / math.max(1, screen.width - 24) * 2 - 1).clamp(-1.0, 1.0);

    return Material(
      key: const ValueKey<String>(popupKey),
      type: MaterialType.transparency,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: AnimatedBuilder(
                animation: grow,
                builder: (context, _) {
                  final dim = ColoredBox(color: Colors.black.withValues(alpha: 0.38 * grow.value));
                  final sigma = 8 * grow.value;
                  // A blur this faint over Apple's native tab bar outlines it in black for a
                  // frame or two as the picker opens and closes: no blur until it is strong.
                  if (sigma < _minBlurSigma) return dim;
                  return BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: dim,
                  );
                },
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: bottom,
            child: AnimatedBuilder(
              animation: grow,
              builder: (context, child) => Opacity(
                opacity: grow.value.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: 0.4 + 0.6 * grow.value,
                  alignment: Alignment(originX, 1),
                  child: child,
                ),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: math.min(maxHeight, screen.height * 0.72)),
                child: _Panel(items: items, selectedCode: selectedCode),
              ),
            ),
          ),
          if (anchor != null)
            Positioned(
              left: anchor.center.dx - 24,
              top: anchor.center.dy - 24,
              child: _CloseButton(animation: animation),
            ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.items, this.selectedCode});

  final List<LearningLanguageOrderedItem> items;
  final String? selectedCode;

  static const _columns = 4;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    // Each section's flags in rows of [_columns].
    final children = <Widget>[];
    var section = <Language>[];
    void flush() {
      if (section.isEmpty) return;
      final languages = section;
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth / _columns;
              return Wrap(
                children: [
                  for (final language in languages)
                    SizedBox(
                      width: width,
                      child: _FlagCell(language: language, selected: language.code == selectedCode),
                    ),
                ],
              );
            },
          ),
        ),
      );
      section = <Language>[];
    }

    for (final item in items) {
      if (item is LearningLanguageSectionHeader) {
        flush();
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
            child: LanguageMenuSectionHeaderTile(header: item, label: languageMenuSectionLabel(l10n, item)),
          ),
        );
      } else if (item is Language) {
        section.add(item);
      }
    }
    flush();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 30, offset: Offset(0, 10))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
              child: Text(
                l10n.authSelectLearningLanguage,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A flag (all one size, rounded corners, a soft shadow) with the language's name under it;
/// the current one framed and checked.
class _FlagCell extends StatelessWidget {
  const _FlagCell({required this.language, required this.selected});

  static const _width = 60.0;
  static const _height = 42.0;
  static const _radius = 9.0;

  final Language language;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    // An emblem (the ancient and fictional languages) is shown whole, not cropped to the tile.
    final fit = isLanguageEmblem(language.code) ? BoxFit.contain : BoxFit.cover;
    return InkWell(
      key: ValueKey<String>(LearningLanguagePopup.flagKey(language.code)),
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        HapticFeedback.selectionClick();
        Navigator.of(context).pop(language.code);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: _width + 6,
                  height: _height + 6,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(_radius + 3),
                    border: Border.all(
                      color: selected ? scheme.primary : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_radius),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: dark ? 0.45 : 0.18),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(_radius),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: FittedBox(
                              fit: fit,
                              child: LanguageFlagWidget(languageCode: language.code, size: _width * 1.4),
                            ),
                          ),
                          // A thin inner edge and a faint gloss, so light flags keep their shape.
                          DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(_radius),
                              border: Border.all(color: Colors.black.withValues(alpha: 0.12), width: 0.6),
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.white.withValues(alpha: 0.18),
                                  Colors.white.withValues(alpha: 0),
                                  Colors.black.withValues(alpha: 0.06),
                                ],
                                stops: const [0, 0.5, 1],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (selected)
                  Positioned(
                    right: -5,
                    bottom: -5,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: scheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.surface, width: 2),
                      ),
                      child: Icon(Icons.check_rounded, size: 14, color: scheme.onPrimary),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              getLanguageDisplayName(context, language),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                height: 1.15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the flag item was: a round close button that turns in as the picker opens.
class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutBack);
    return GestureDetector(
      key: const ValueKey<String>(LearningLanguagePopup.closeKey),
      onTap: () => Navigator.of(context).pop(),
      child: AnimatedBuilder(
        animation: curve,
        builder: (context, child) => Transform.rotate(
          angle: (1 - curve.value) * -math.pi / 2,
          child: Transform.scale(scale: 0.6 + 0.4 * curve.value, child: child),
        ),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: scheme.surface,
            shape: BoxShape.circle,
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: Icon(Icons.close_rounded, color: scheme.onSurface),
        ),
      ),
    );
  }
}
