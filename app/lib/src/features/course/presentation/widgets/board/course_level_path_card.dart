import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_board_levels.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_board.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_layout.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_path_background.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_action_button.dart';

/// Top padding 12 + chip ~36 + bottom padding 18.
const _kCourseCefrTabBandHeight = 66.0;

/// The course path: a tab per CEFR level over the backdrop, and below it the goose board of the
/// selected level. Swiping sideways moves between levels; the card's height follows the board.
class CourseLevelPathCard extends StatefulWidget {
  const CourseLevelPathCard({
    super.key,
    required this.levels,
    required this.path,
    required this.selectedCefr,
    required this.onSelectedCefr,
    required this.onOpen,
    this.onContinue,
  });

  final List<CourseLevel> levels;

  /// The levels' stops, and the stop to go to next.
  final CoursePath path;
  final String? selectedCefr;
  final ValueChanged<String> onSelectedCefr;
  final ValueChanged<CourseStop> onOpen;
  final VoidCallback? onContinue;

  static String tabKey(String cefr) => 'course-tab-$cefr';

  /// The level tabs' band above the board.
  static const tabBandHeight = _kCourseCefrTabBandHeight;

  @override
  State<CourseLevelPathCard> createState() => _CourseLevelPathCardState();
}

class _CourseLevelPathCardState extends State<CourseLevelPathCard> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _indexOf(widget.selectedCefr));
  }

  @override
  void didUpdateWidget(covariant CourseLevelPathCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_pageController.hasClients) return;
    final next = _indexOf(widget.selectedCefr);
    if ((_pageController.page?.round() ?? next) == next) return;
    _pageController.jumpToPage(next);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  int _indexOf(String? cefr) {
    final index = widget.levels.indexWhere((level) => level.cefr == cefr);
    return index < 0 ? 0 : index;
  }

  void _onPageChanged(int index) {
    if (index < 0 || index >= widget.levels.length) return;
    final level = widget.levels[index];
    if (level.cefr != widget.selectedCefr) widget.onSelectedCefr(level.cefr);
  }

  void _onTabTap(CourseLevel level) {
    final index = _indexOf(level.cefr);
    if (_pageController.hasClients && (_pageController.page?.round() ?? index) != index) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else if (level.cefr != widget.selectedCefr) {
      widget.onSelectedCefr(level.cefr);
    }
  }

  double _boardHeight(CourseLevel level, double width) =>
      CourseGooseBoard.heightFor(stops: widget.path.stopsOf(level.cefr), cefr: level.cefr, width: width);

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final levels = widget.levels;
    if (levels.isEmpty) return const SizedBox.shrink();

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
        boxShadow: LearnHubTileChrome.shadow,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(LearnHubTileChrome.radius),
          border: Border.all(
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.white.withValues(alpha: 0.09)
                : colorScheme.outline.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return AnimatedBuilder(
              animation: _pageController,
              builder: (context, child) {
                final page = _pageController.hasClients
                    ? (_pageController.page ?? _indexOf(widget.selectedCefr).toDouble())
                    : _indexOf(widget.selectedCefr).toDouble();
                final left = page.floor().clamp(0, levels.length - 1);
                final right = page.ceil().clamp(0, levels.length - 1);
                final t = (page - left).clamp(0.0, 1.0);
                final height = _kCourseCefrTabBandHeight +
                    Tween<double>(
                      begin: _boardHeight(levels[left], width),
                      end: _boardHeight(levels[right], width),
                    ).transform(t);
                return SizedBox(height: height, child: child);
              },
              child: Stack(
                children: [
                  PageView.builder(
                    key: const ValueKey<String>('course-path-pages'),
                    controller: _pageController,
                    physics: const PageScrollPhysics(parent: ClampingScrollPhysics()),
                    itemCount: levels.length,
                    onPageChanged: _onPageChanged,
                    itemBuilder: (context, index) {
                      final level = levels[index];
                      return Stack(
                        children: [
                          Positioned.fill(child: CourseGoosePathBackground(cefr: level.cefr)),
                          Padding(
                            padding: const EdgeInsets.only(top: _kCourseCefrTabBandHeight),
                            child: CourseGooseBoard(
                              stops: widget.path.stopsOf(level.cefr),
                              cefr: level.cefr,
                              hereStopKey: widget.path.current?.key,
                              newCount: widget.path.newCardIds.length,
                              practiceCount: widget.path.practiceCardIds.length,
                              isLocked: widget.path.isLocked,
                              onOpen: widget.onOpen,
                              onContinue: widget.onContinue,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: _kCourseCefrTabBandHeight,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                      child: _CefrTabTrack(
                        children: [
                          for (final level in levels)
                            Expanded(
                              child: _CefrTabChip(
                                cefr: level.cefr,
                                selected: level.cefr == widget.selectedCefr,
                                unlocked: true,
                                complete: level.isComplete,
                                onTap: (_) => _onTabTap(level),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The frosted bar the level tabs sit in, over the top of the backdrop.
class _CefrTabTrack extends StatelessWidget {
  const _CefrTabTrack({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        color: dark ? const Color(0x8C18201E) : const Color(0xB8FFFFFF),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.9),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.3 : 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _CefrTabChip extends StatelessWidget {
  const _CefrTabChip({
    required this.cefr,
    required this.selected,
    required this.unlocked,
    required this.complete,
    required this.onTap,
  });

  final String cefr;
  final bool selected;
  final bool unlocked;
  final bool complete;
  final ValueChanged<BuildContext> onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final fill = courseCefrTabGradient(cefr);
    // The deep accent is unreadable on the dark bar; its highlight reads.
    final accent = dark ? fill.first : courseCefrTabAccent(cefr);
    final labelColor = selected
        ? Colors.white
        : unlocked
            ? accent
            : colorScheme.onSurface.withValues(alpha: dark ? 0.35 : 0.4);
    final radius = BorderRadius.circular(10);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          key: ValueKey<String>('course-tab-$cefr'),
          onTap: () => onTap(context),
          borderRadius: radius,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: selected
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [fill[1], fill.last],
                    )
                  : null,
              border: selected
                  ? Border.all(
                      color: Colors.white.withValues(alpha: dark ? 0.3 : 0.7),
                    )
                  : null,
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: fill.last.withValues(alpha: dark ? 0.6 : 0.4),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  cefr,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: labelColor,
                    shadows: selected
                        ? [
                            Shadow(
                              color: Colors.black.withValues(alpha: 0.25),
                              blurRadius: 2,
                              offset: const Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                ),
                if (unlocked && complete) ...[
                  const SizedBox(width: 3),
                  Icon(
                    Icons.check_rounded,
                    size: 13,
                    color: selected ? Colors.white : accent,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CoursePathSubtitle extends StatelessWidget {
  const CoursePathSubtitle({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colorScheme.onSurface.withValues(alpha: 0.55),
            ),
      ),
    );
  }
}
