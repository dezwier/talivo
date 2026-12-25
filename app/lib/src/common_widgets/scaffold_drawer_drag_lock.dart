import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Counts what is open over the home (a lesson, an article, the full cards) and owns the
/// left-edge swipe: the home's own edge swipes (the mode switch, StudyModeEdgeSwipe) are off
/// meanwhile. (The edge once opened the home [Scaffold]'s info drawer: hence the names.)
class ScaffoldDrawerDragLockController extends ChangeNotifier {
  int _locks = 0;

  bool get dragEnabled => _locks == 0;

  void acquire() {
    _locks += 1;
    notifyListeners();
  }

  void release() {
    if (_locks == 0) return;
    _locks -= 1;
    // A lock is let go as its overlay is disposed, mid-frame, when no listener may rebuild: they
    // hear of it after the frame.
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) notifyListeners();
      });
      SchedulerBinding.instance.scheduleFrame();
    } else {
      notifyListeners();
    }
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ScaffoldDrawerDragLockScope extends InheritedWidget {
  const ScaffoldDrawerDragLockScope({
    super.key,
    required this.controller,
    required super.child,
  });

  final ScaffoldDrawerDragLockController controller;

  static ScaffoldDrawerDragLockController? maybeOf(BuildContext context) {
    return context
        .getInheritedWidgetOfExactType<ScaffoldDrawerDragLockScope>()
        ?.controller;
  }

  @override
  bool updateShouldNotify(covariant ScaffoldDrawerDragLockScope oldWidget) {
    return oldWidget.controller != controller;
  }
}

/// Turns the home's edge swipes off while mounted.
class LockScaffoldDrawerDrag extends StatefulWidget {
  const LockScaffoldDrawerDrag({super.key, required this.child});

  final Widget child;

  @override
  State<LockScaffoldDrawerDrag> createState() => _LockScaffoldDrawerDragState();
}

class _LockScaffoldDrawerDragState extends State<LockScaffoldDrawerDrag> {
  ScaffoldDrawerDragLockController? _controller;
  bool _acquired = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ScaffoldDrawerDragLockScope.maybeOf(context);
    if (next == _controller) return;
    _release();
    _controller = next;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _acquired || _controller == null) return;
      _controller!.acquire();
      _acquired = true;
    });
  }

  @override
  void dispose() {
    _release();
    super.dispose();
  }

  void _release() {
    if (!_acquired) return;
    _controller?.release();
    _acquired = false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
