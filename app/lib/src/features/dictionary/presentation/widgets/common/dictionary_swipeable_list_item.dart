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

  /// Bottom gutter as trailing space so Y-flip / swipe paint is not clipped by
  /// [SizeTransition]'s internal [ClipRect] (only used while collapsing).
  Widget _rowWithGutter(Widget cardChild) {
    final p = widget.rowPadding;
    if (p == EdgeInsets.zero) return cardChild;
    return Padding(
      padding: EdgeInsets.fromLTRB(p.left, p.top, p.right, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          cardChild,
          SizedBox(height: p.bottom),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.swipeEnabled) return _rowWithGutter(widget.child);

    final swipeContent = _collapsing
        ? SizedBox(
            height: _collapsedPlaceholderHeight,
            width: double.infinity,
          )
        : KeyedSubtree(
            key: _measureKey,
            child: _rowWithGutter(
              DictionaryCardSwipeShell(
                onDismissWillStart: widget.onDismissStarted,
                onDismissed: _onSwipeDismissed,
                child: widget.child,
              ),
            ),
          );

    // SizeTransition always wraps a ClipRect; skip it at rest so flip overflow
    // can paint into the transparent gutter between rows.
    if (!_collapsing) {
      return ClipRect(
        clipBehavior: Clip.none,
        child: swipeContent,
      );
    }

    return ClipRect(
      clipBehavior: Clip.none,
      child: SizeTransition(
        sizeFactor: Tween<double>(begin: 1, end: 0).animate(_collapseAnimation),
        axisAlignment: -1,
        child: swipeContent,
      ),
    );
  }
}
