part of 'course_goose_step.dart';

/// Colours of one step token, its label pill and its rim, by state and theme.
///
/// The learn stop you are on is green, the practice stop you are on blue,
/// finished stops (learn and practice) are gold, and stops not yet open recede: frosted white on the bright board, smoked glass on the dark
/// one (washing towards white there would make them the brightest thing on
/// the board and leave their glyph unreadable).
class _StepTone {
  const _StepTone({
    required this.disc,
    required this.rim,
    required this.icon,
    required this.labelFill,
    required this.labelBorder,
    required this.labelInk,
    this.plinth,
    this.glow,
    this.washed = false,
  });

  final List<Color> disc;
  final Color rim;
  final Color icon;
  final List<Color> labelFill;
  final Color labelBorder;
  final Color labelInk;

  /// The darker base under a raised token; null for a step that recedes.
  final Color? plinth;
  final Color? glow;
  final bool washed;

  factory _StepTone.of({
    required bool isHere,
    required bool isComplete,
    required bool locked,
    required bool faded,
    required Brightness brightness,
    bool practice = false,
  }) {
    final dark = brightness == Brightness.dark;
    if (isHere && practice) return _StepTone.practice();
    if (isHere) {
      return const _StepTone(
        disc: [
          Color(0xFFD5E8C6),
          kCourseGooseDoneGreenSoft,
          kCourseGooseDoneGreenDeep
        ],
        rim: Colors.white,
        icon: Colors.white,
        plinth: Color(0xFF345A37),
        glow: kCourseGooseDoneGreenSoft,
        labelFill: [Color(0xFF79A66C), kCourseGooseDoneGreenDeep],
        labelBorder: Color(0xE6FFFFFF),
        labelInk: Colors.white,
      );
    }
    if (faded) {
      return dark
          ? const _StepTone(
              disc: [Color(0xEB46504D), Color(0xEB323937), Color(0xEB252A29)],
              rim: Color(0x4DFFFFFF),
              icon: Color(0xB3FFFFFF),
              labelFill: [Color(0xD92D3432), Color(0xD9232826)],
              labelBorder: Color(0x33FFFFFF),
              labelInk: Color(0xBFFFFFFF),
              washed: true,
            )
          : const _StepTone(
              disc: [Color(0xF5FFFFFF), Color(0xEBF0F2F2), Color(0xE6DCE1E2)],
              rim: Color(0xE6FFFFFF),
              icon: Color(0xFF9EA6AC),
              labelFill: [Color(0xE6FFFFFF), Color(0xE0F4F5F5)],
              labelBorder: Color(0xB3FFFFFF),
              labelInk: Color(0xFF8E979E),
              washed: true,
            );
    }
    final done = isComplete && !locked;
    final disc = done
        ? const [
            Color(0xFFFCE7A2),
            kCourseGooseCurrentGold,
            kCourseGooseCurrentGoldDeep
          ]
        : const [Color(0xFFE6E9EC), Color(0xFFA5ACB5), Color(0xFF6B7280)];
    final plinth = done ? const Color(0xFF7F5C07) : const Color(0xFF474D57);
    final ink = done
        ? (dark ? const Color(0xFFF6D675) : const Color(0xFF8A6508))
        : (dark ? const Color(0xFFD5D9DE) : const Color(0xFF59606A));
    final edge = done
        ? kCourseGooseCurrentGold.withValues(alpha: dark ? 0.4 : 0.45)
        : (dark ? const Color(0x33FFFFFF) : const Color(0x339CA3AF));
    return _StepTone(
      disc: disc,
      rim: Colors.white,
      icon: Colors.white,
      plinth: plinth,
      labelFill: dark
          ? const [Color(0xEB2A302E), Color(0xEB202523)]
          : const [Color(0xFAFFFFFF), Color(0xF2FBF8EF)],
      labelBorder: edge,
      labelInk: ink,
    );
  }

  /// The practice stop to do next: raised like the current learn stop, in the practice colour of
  /// the start card's Practice. Done, it turns gold like any finished stop.
  factory _StepTone.practice() => const _StepTone(
        disc: [Color(0xFFD9ECF4), LearnHubActionButton.practiceTint, Color(0xFF4F87A0)],
        rim: Colors.white,
        icon: Colors.white,
        plinth: Color(0xFF2F5F74),
        glow: LearnHubActionButton.practiceTint,
        labelFill: [Color(0xFF6FA6BE), Color(0xFF4F87A0)],
        labelBorder: Color(0xE6FFFFFF),
        labelInk: Colors.white,
      );
}

class _StepNode extends StatelessWidget {
  const _StepNode({
    required this.nodeKey,
    required this.icon,
    required this.showCheck,
    required this.showDue,
    this.showLock = false,
    this.dueKey,
    required this.label,
    required this.size,
    required this.tone,
    required this.locked,
    required this.isHere,
    required this.isSelected,
    required this.onOpen,
    required this.onLockedTap,
  });

  final String nodeKey;
  final IconData icon;
  final bool showCheck;
  final bool showDue;

  /// A small lock: the stop waits for the one to go to next.
  final bool showLock;
  final String? dueKey;
  final String label;
  final double size;
  final _StepTone tone;
  final bool locked;
  final bool isHere;
  final bool isSelected;
  final VoidCallback onOpen;
  final ValueChanged<BuildContext>? onLockedTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final plinth = tone.plinth;
    final glow = tone.glow;

    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey<String>(nodeKey),
            onTap: locked ? () => onLockedTap?.call(context) : onOpen,
            customBorder: const CircleBorder(),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: tone.disc,
                ),
                border: Border.all(
                  color: tone.rim,
                  width: tone.washed ? 1.6 : (isHere ? 3.2 : 2.6),
                ),
                boxShadow: [
                  if (glow != null)
                    BoxShadow(
                      color: glow.withValues(alpha: dark ? 0.6 : 0.55),
                      blurRadius: 22,
                      spreadRadius: 2,
                    ),
                  if (plinth != null) ...[
                    // The token's own thickness: a solid base just below it.
                    BoxShadow(color: plinth, offset: const Offset(0, 4)),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.45 : 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 7),
                    ),
                  ] else
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? 0.35 : 0.07),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  if (isSelected && !isHere)
                    BoxShadow(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.28),
                      blurRadius: 8,
                    ),
                ],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  if (isHere && glow != null) ...[
                    _HaloRing(inset: -6, color: glow, alpha: 0.75, width: 2),
                    _HaloRing(inset: -12, color: glow, alpha: 0.26, width: 1.4),
                  ],
                  if (!tone.washed)
                    Positioned(
                      top: size * 0.07,
                      left: size * 0.2,
                      right: size * 0.2,
                      height: size * 0.34,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.all(
                              Radius.elliptical(size * 0.3, size * 0.17),
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.42),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Icon(
                    icon,
                    size: size * 0.46,
                    color: tone.icon,
                    shadows: tone.washed
                        ? null
                        : [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.28),
                              blurRadius: 3,
                              offset: const Offset(0, 1.5),
                            ),
                          ],
                  ),
                  if (showCheck && !showDue)
                    const Positioned(
                      right: -4,
                      top: -2,
                      child: _CornerBadge(
                        border: kCourseGooseCurrentGold,
                        icon: Icons.check_rounded,
                        iconColor: kCourseGooseCurrentGoldDeep,
                      ),
                    ),
                  if (showLock)
                    const Positioned(
                      right: -4,
                      top: -2,
                      child: _CornerBadge(
                        border: Color(0xFFC5CBD1),
                        icon: Icons.lock_rounded,
                        iconColor: Color(0xFF8E979E),
                      ),
                    ),
                  if (showDue)
                    Positioned(
                      key: dueKey == null ? null : ValueKey<String>(dueKey!),
                      right: -4,
                      top: -2,
                      child: const _CornerBadge(
                        border: kCourseGooseDueOrange,
                        icon: Icons.schedule_rounded,
                        iconColor: kCourseGooseDueOrangeDeep,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A still ring around the current step, like a ripple on water.
class _HaloRing extends StatelessWidget {
  const _HaloRing({
    required this.inset,
    required this.color,
    required this.alpha,
    required this.width,
  });

  final double inset;
  final Color color;
  final double alpha;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: inset,
      top: inset,
      right: inset,
      bottom: inset,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: alpha),
              width: width,
            ),
          ),
        ),
      ),
    );
  }
}

class _StepLabelBadge extends StatelessWidget {
  const _StepLabelBadge({
    required this.label,
    required this.labelKey,
    required this.tone,
    required this.onTap,
    this.detail,
    this.detailKey,
  });

  final String label;
  final String labelKey;

  /// A quieter second line: the stop's progress ("3/10").
  final String? detail;
  final String? detailKey;
  final _StepTone tone;
  final ValueChanged<BuildContext> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return GestureDetector(
      key: ValueKey<String>(labelKey),
      onTap: () => onTap(context),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: tone.labelFill,
          ),
          border: Border.all(color: tone.labelBorder, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: tone.washed ? (dark ? 0.25 : 0.05) : (dark ? 0.4 : 0.14),
              ),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kCourseGooseLabelMaxWidth),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                    height: 1.1,
                    color: tone.labelInk,
                  ),
                ),
                if (detail != null)
                  Text(
                    detail!,
                    key: detailKey == null ? null : ValueKey<String>(detailKey!),
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: tone.labelInk.withValues(alpha: 0.72),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ContinueChip extends StatelessWidget {
  const _ContinueChip({
    required this.nextLabel,
    required this.articleTitle,
    required this.articleSubtitle,
    required this.tuckedFromLeft,
    required this.onPressed,
    this.practice = false,
  });

  /// The next stop is a practice stop: the chip takes its blue.
  final bool practice;
  final String nextLabel;
  final String articleTitle;
  final String articleSubtitle;
  final bool tuckedFromLeft;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final title = articleTitle.trim();
    final subtitle = articleSubtitle.trim();
    const tuckPad = kCourseGooseContinueTuck + 6;
    final soft = practice ? LearnHubActionButton.practiceTint : kCourseGooseDoneGreenSoft;
    final deep = practice ? const Color(0xFF4F87A0) : kCourseGooseDoneGreenDeep;
    final accent = dark ? (practice ? const Color(0xFFB5DCEC) : const Color(0xFFAED19D)) : deep;
    final radius = BorderRadius.circular(LearnHubTileChrome.radius + 2);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xF5263230), Color(0xF51D2423)]
              : [const Color(0xFCFFFFFF), practice ? const Color(0xF7EFF6FA) : const Color(0xF7F3F8EF)],
        ),
        border: Border.all(
          color: soft.withValues(alpha: dark ? 0.4 : 0.6),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.4 : 0.13),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: soft.withValues(alpha: 0.18),
            blurRadius: 22,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey<String>('course-continue'),
          onTap: onPressed,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              tuckedFromLeft ? tuckPad : 12,
              10,
              tuckedFromLeft ? 10 : tuckPad,
              10,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        nextLabel.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          height: 1.1,
                          color: accent,
                        ),
                      ),
                      if (title.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                      ],
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w500,
                            height: 1.2,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.58),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [practice ? const Color(0xFF7FB2C8) : const Color(0xFF8DB57E), deep],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: deep.withValues(alpha: 0.4),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small white disc on the token's corner: learned (a check) or due (a clock).
class _CornerBadge extends StatelessWidget {
  const _CornerBadge({
    required this.border,
    required this.icon,
    required this.iconColor,
  });

  final Color border;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 3,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Icon(icon, size: 14, color: iconColor),
    );
  }
}
