import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_board.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_level_path_card.dart';

/// The whole goose board, a level at a time, shown in place on the Course tab (in an InPlacePage):
/// opened on the level [controller] has selected and scrolled so the current stop sits a third
/// down. A stop opens through [onOpenStop]; the Next chip through [onContinue].
class CourseBoardView extends StatefulWidget {
  const CourseBoardView({super.key, required this.controller, required this.onOpenStop, this.onContinue});

  final CourseController controller;
  final ValueChanged<CourseStop> onOpenStop;
  final VoidCallback? onContinue;

  static const listKey = 'course-board-list';

  /// Room around the board, as on the tab.
  static const _padding = EdgeInsets.fromLTRB(16, 4, 16, 24);

  @override
  State<CourseBoardView> createState() => _CourseBoardViewState();
}

class _CourseBoardViewState extends State<CourseBoardView> {
  final _scroll = ScrollController();
  double _width = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToHere());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The current stop a third down the view, when it is on the level shown.
  void _scrollToHere() {
    if (!mounted || !_scroll.hasClients) return;
    final controller = widget.controller;
    final here = controller.currentStop;
    if (here == null || here.cefr != controller.selectedCefr) return;
    final center = CourseGooseBoard.stopCenter(
      stops: controller.path.stopsOf(here.cefr),
      cefr: here.cefr,
      width: _width - CourseBoardView._padding.horizontal - 2, // the card's border
      stopKey: here.key,
    );
    if (center == null) return;
    final y = CourseBoardView._padding.top + CourseLevelPathCard.tabBandHeight + center.dy;
    final target = y - _scroll.position.viewportDimension / 3;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            return ListView(
              key: const ValueKey<String>(CourseBoardView.listKey),
              controller: _scroll,
              // Past the end, room for Apple's floating tab bar.
              padding: CourseBoardView._padding +
                  EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
              children: [
                if (controller.levels.isNotEmpty)
                  CourseLevelPathCard(
                    levels: controller.levels,
                    path: controller.path,
                    selectedCefr: controller.selectedCefr,
                    onSelectedCefr: controller.selectLevel,
                    onOpen: widget.onOpenStop,
                    onContinue: widget.onContinue,
                  ),
              ],
            );
          },
        );
      },
    );
  }
}
