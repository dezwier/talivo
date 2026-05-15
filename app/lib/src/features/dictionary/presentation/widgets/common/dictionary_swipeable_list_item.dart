import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_swipe_shell.dart';

/// Dictionary list row: practice-style swipe dismiss, then height collapse before removal.
class DictionarySwipeableListItem extends StatefulWidget {
  final Widget child;
  final VoidCallback onRemoved;
  final VoidCallback? onDismissStarted;
  final EdgeInsets rowPadding;
  final bool swipeEnabled;

  const DictionarySwipeableListItem({
    super.key,
    required this.child,
    required this.onRemoved,
    this.onDismissStarted,
    this.rowPadding = EdgeInsets.zero,
    this.swipeEnabled = true,
  });

  @override
  State<DictionarySwipeableListItem> createState() =>
      _DictionarySwipeableListItemState();
}

class _DictionarySwipeableListItemState extends State<DictionarySwipeableListItem>
    with SingleTickerProviderStateMixin {
  static const Duration _collapseDuration = Duration(milliseconds: 280);

  final GlobalKey _measureKey = GlobalKey();
  late final AnimationController _collapseController;
  late final Animation<double> _collapseAnimation;
  bool _collapsing = false;
  bool _dismissed = false;
  double? _collapsedPlaceholderHeight;

  @override
  void initState() {
    super.initState();
    _collapseController = AnimationController(
      vsync: this,
      duration: _collapseDuration,
    );
    _collapseAnimation = CurvedAnimation(
      parent: _collapseController,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    _collapseController.dispose();
    super.dispose();
  }

  Future<void> _onSwipeDismissed(bool swipedRight) async {
    if (_dismissed) return;
    _dismissed = true;

    final box = _measureKey.currentContext?.findRenderObject() as RenderBox?;
    final measuredHeight = box?.size.height;
    if (measuredHeight == null || measuredHeight <= 0) {
      widget.onRemoved();
      return;
    }

    setState(() {
      _collapsedPlaceholderHeight = measuredHeight;
      _collapsing = true;
    });

    await _collapseController.forward();
    if (!mounted) return;
    widget.onRemoved();
  }

  Widget _paddedChild(Widget child) {
    if (widget.rowPadding == EdgeInsets.zero) return child;
    return Padding(padding: widget.rowPadding, child: child);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.swipeEnabled) return _paddedChild(widget.child);

    final swipeContent = _collapsing
        ? SizedBox(
            height: _collapsedPlaceholderHeight,
            width: double.infinity,
          )
        : KeyedSubtree(
            key: _measureKey,
            child: _paddedChild(
              DictionaryCardSwipeShell(
                onDismissWillStart: widget.onDismissStarted,
                onDismissed: _onSwipeDismissed,
                child: widget.child,
              ),
            ),
          );

    return ClipRect(
      clipBehavior: Clip.none,
      child: SizeTransition(
        sizeFactor: _collapsing
            ? Tween<double>(begin: 1, end: 0).animate(_collapseAnimation)
            : const AlwaysStoppedAnimation(1),
        axisAlignment: -1,
        child: swipeContent,
      ),
    );
  }
}
