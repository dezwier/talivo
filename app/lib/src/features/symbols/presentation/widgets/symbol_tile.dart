import 'package:flutter/material.dart';

import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_font.dart';

/// A symbol as a small tile: the symbol large, its sound under it. Used wherever symbols are
/// listed (the cards screen, a lesson's summary and report, a bin's sheet). [dimmed] is a symbol
/// not learned yet; [showSound] false hides the sound and [showSymbol] false the symbol (a side
/// of a small card that turns: the script alone, or its sound alone to recall it from).
class SymbolTile extends StatelessWidget {
  const SymbolTile({
    super.key,
    required this.card,
    this.onTap,
    this.dimmed = false,
    this.showSound = true,
    this.showSymbol = true,
    this.badge,
    this.tint,
    this.size = 76,
    this.expand = false,
  });

  final SymbolCard card;
  final VoidCallback? onTap;
  final bool dimmed;
  final bool showSound;
  final bool showSymbol;

  /// A small mark in the corner (due, mastered).
  final Widget? badge;
  /// A colour laid over the box (its card's, as strong as the symbol is learned); the symbol and
  /// its sound are drawn light where that makes the box dark.
  final Color? tint;
  final double size;

  /// As wide as its place allows ([size] is then its height only): a cell of a grid.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fill = tint == null ? scheme.surface : Color.alphaBlend(tint!, scheme.surface);
    final onFill = tint == null
        ? scheme.onSurface
        : (fill.computeLuminance() > 0.42 ? const Color(0xFF1B1B1F) : Colors.white);
    final ink = onFill.withValues(alpha: dimmed ? 0.38 : 1);
    final sound = card.shortSound;
    final long = sound.length > 8;
    return Semantics(
      button: onTap != null,
      label: '${card.symbol}, ${card.sound}',
      excludeSemantics: true,
      child: Material(
        color: dimmed ? scheme.surface.withValues(alpha: 0.6) : fill,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: expand ? null : size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.outline.withValues(alpha: dimmed ? 0.12 : 0.22)),
            ),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showSymbol)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            card.symbol,
                            maxLines: 1,
                            style: symbolFont(TextStyle(fontSize: size * (showSound ? 0.42 : 0.5), height: 1.1, color: ink)),
                          ),
                        ),
                      if (showSound)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            long ? '…' : sound,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            // Alone, the sound is the side's subject.
                            style: (showSymbol ? theme.textTheme.labelMedium : theme.textTheme.titleMedium)?.copyWith(
                              color: ink.withValues(alpha: dimmed ? 0.38 : (showSymbol ? 0.7 : 1)),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (badge != null)
                  Positioned(top: 5, right: 5, child: IconTheme.merge(data: IconThemeData(color: tint == null ? scheme.primary : ink), child: badge!)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
