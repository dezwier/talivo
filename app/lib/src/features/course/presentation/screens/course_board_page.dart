import 'dart:async';

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_board.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_level_path_card.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Runs [action] after closing the board page (a lesson starts on the tab, under it).
typedef CourseBoardClose = void Function(VoidCallback action);

/// Pushes the whole goose board over the tab, on the current stop's level and scrolled to that
/// stop. A stop opens through [onOpenStop] (the tab's own), which closes the page with its
/// [CourseBoardClose] when it starts a lesson; the Next chip closes it, then [onContinue]. The page
/// follows [controller]: once there is no board (signed out, another pair) it closes.
Future<void> showCourseBoardPage(
  BuildContext context, {
  required CourseController controller,
  required void Function(CourseStop stop, CourseBoardClose closeThen) onOpenStop,
  VoidCallback? onContinue,
}) {
  controller.showCurrentLevel();
  late final MaterialPageRoute<void> route;
  final navigator = Navigator.of(context);
  void close() {
    if (!route.isActive) return;
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  }

  void closeThen(VoidCallback action) {
    close();
    action();
  }

  route = MaterialPageRoute<void>(
    builder: (_) => CourseBoardPage(
      controller: controller,
      onOpenStop: (stop) => onOpenStop(stop, closeThen),
      onContinue: onContinue == null ? null : () => closeThen(onContinue),
      onGone: close,
    ),
  );
  return navigator.push(route);
}

class CourseBoardPage extends StatefulWidget {
  const CourseBoardPage({
    super.key,
    required this.controller,
    required this.onOpenStop,
    this.onContinue,
    required this.onGone,
  });

  final CourseController controller;
  final ValueChanged<CourseStop> onOpenStop;
  final VoidCallback? onContinue;

  /// The board is gone: the page closes.
  final VoidCallback onGone;

  static const pageKey = 'course-board-page';

  /// Room around the board, as on the tab.
  static const _padding = EdgeInsets.fromLTRB(16, 12, 16, 24);

  @override
  State<CourseBoardPage> createState() => _CourseBoardPageState();
}

class _CourseBoardPageState extends State<CourseBoardPage> {
  final _scroll = ScrollController();
  bool _gone = false;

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
    final width = MediaQuery.sizeOf(context).width;
    final center = CourseGooseBoard.stopCenter(
      stops: controller.path.stopsOf(here.cefr),
      cefr: here.cefr,
      width: width - CourseBoardPage._padding.horizontal - 2, // the card's border
      stopKey: here.key,
    );
    if (center == null) return;
    final y = CourseBoardPage._padding.top + CourseLevelPathCard.tabBandHeight + center.dy;
    final target = y - _scroll.position.viewportDimension / 3;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      key: const ValueKey<String>(CourseBoardPage.pageKey),
      appBar: AppBar(title: Text(l10n.coursePathTitle)),
      body: AppSnackbarHost(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final controller = widget.controller;
            if (controller.board == null || controller.levels.isEmpty) {
              if (!_gone) {
                _gone = true;
                scheduleMicrotask(widget.onGone);
              }
              return const SizedBox.shrink();
            }
            return ListView(
              controller: _scroll,
              padding: CourseBoardPage._padding,
              children: [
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
        ),
      ),
    );
  }
}
