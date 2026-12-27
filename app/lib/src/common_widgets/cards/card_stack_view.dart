import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';

/// The full cards of a Cards grid, opened over it at the card that was tapped ([initialIndex]):
/// one full-width card under the other, scrolling on to the next ones and back to the ones
/// before. The view button floats over them as over the grid, with a button that closes them;
/// Back and a swipe from the left edge close them too ([onClose]). The last child of the
/// screen's Stack.
///
/// The grid and the full cards are two views of the same cards: the tapped card grows out of its
/// small card in the grid ([tileRectOf]) while the others fade in over the grid, and closing
/// shrinks the card in view back into its small card ([onReveal] first brings that one on
/// screen in the grid). Without a small card to go by, the cards fade.
///
/// A card is built by [itemBuilder] as it comes into view. A card without a height of its own (a
/// symbol's, a rule's) goes in a [CardStackItem].
class CardStackView extends StatefulWidget {
  const CardStackView({
    super.key,
    required this.itemCount,
    required this.initialIndex,
    required this.itemBuilder,
    required this.onClose,
    this.onNearEnd,
    this.tileRectOf,
    this.onReveal,
    this.viewButton = const CardsViewButton(),
  });

  /// The screen's view button, floating over the full cards as over its grid.
  final Widget viewButton;

  final int itemCount;
  final int initialIndex;
  final IndexedWidgetBuilder itemBuilder;
  final VoidCallback onClose;

  /// The last cards are in view: more may be loaded.
  final VoidCallback? onNearEnd;

  /// Where the small card of the card at an index is on screen (global); null when the grid
  /// does not have it built.
  final Rect? Function(int index)? tileRectOf;

  /// Brings the small card of the card at an index on screen in the grid under the full cards.
  final void Function(int index)? onReveal;

  static const viewKey = 'card-stack-view';
  static const closeKey = 'card-stack-close';

  /// How long a card takes between its small card and its full one.
  static const morphDuration = Duration(milliseconds: 280);

  @override
  State<CardStackView> createState() => _CardStackViewState();
}

class _CardStackViewState extends State<CardStackView> with SingleTickerProviderStateMixin {
  final _center = GlobalKey();
  final _view = GlobalKey();
  late final int _first = widget.initialIndex.clamp(0, math.max(0, widget.itemCount - 1));
  late final AnimationController _shown = AnimationController(vsync: this, duration: CardStackView.morphDuration);
  late final Animation<double> _curve =
      CurvedAnimation(parent: _shown, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);

  /// The full cards that are built, by index: where each is, for the morph.
  final _cards = <int, GlobalKey>{};

  /// The card that morphs (the tapped one opening, the one in view closing), its small card's
  /// place and its own, both in this view's coordinates; null: it fades with the others.
  late int _morphing = _first;
  Rect? _from;
  Rect? _to;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    // The cards are laid out once, unseen, to know where the tapped one lies.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _measure(_first));
      _shown.forward();
    });
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  RenderBox? get _box {
    final box = _view.currentContext?.findRenderObject();
    return box is RenderBox && box.hasSize ? box : null;
  }

  /// Reads where the card at [index] and its small card are; without either, no morph.
  void _measure(int index) {
    _morphing = index;
    _from = _to = null;
    final view = _box;
    final card = _cards[index]?.currentContext?.findRenderObject();
    final tile = widget.tileRectOf?.call(index);
    if (view == null || card is! RenderBox || !card.hasSize || tile == null) return;
    _from = view.globalToLocal(tile.topLeft) & tile.size;
    _to = card.localToGlobal(Offset.zero, ancestor: view) & card.size;
  }

  /// The card in view: the first one that reaches under the top of the view.
  int _inView() {
    final view = _box;
    if (view == null) return _first;
    final built = _cards.keys.toList()..sort();
    for (final index in built) {
      final card = _cards[index]?.currentContext?.findRenderObject();
      if (card is! RenderBox || !card.hasSize) continue;
      final rect = card.localToGlobal(Offset.zero, ancestor: view) & card.size;
      if (rect.bottom > view.size.height * 0.2 && rect.top < view.size.height) return index;
    }
    return _first;
  }

  /// Closes: the card in view shrinks into its small card, the rest fades, then [onClose].
  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    final index = _inView();
    final binding = WidgetsBinding.instance;
    // Twice: a small card the grid had not built is there after the first.
    for (var pass = 0; pass < 2 && widget.onReveal != null; pass++) {
      widget.onReveal!(index);
      binding.scheduleFrame();
      await binding.endOfFrame;
      if (!mounted) return;
    }
    setState(() => _measure(index));
    await _shown.reverse();
    if (mounted) widget.onClose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 800) widget.onNearEnd?.call();
    return false;
  }

  /// The card at [index]: the morphing one between its small card's place and its own, any
  /// other fading with the view.
  Widget _card(BuildContext context, int index) {
    final child = widget.itemBuilder(context, index);
    return KeyedSubtree(
      key: _cards.putIfAbsent(index, () => GlobalKey(debugLabel: 'card-stack-$index')),
      child: AnimatedBuilder(
        animation: _curve,
        child: child,
        builder: (context, child) {
          final t = _curve.value;
          final from = _from, to = _to;
          if (index != _morphing || from == null || to == null || to.width <= 0) {
            return Opacity(opacity: t, child: child);
          }
          final rect = Rect.lerp(from, to, t)!;
          final scale = rect.width / to.width;
          return Transform(
            transform: Matrix4.identity()
              // ignore: deprecated_member_use
              ..translate(rect.left - to.left, rect.top - to.top)
              // ignore: deprecated_member_use
              ..scale(scale, scale, 1.0),
            child: ClipRect(
              // As high as the small card while it is one; a full card is not cut.
              clipper: t >= 1 ? null : _TopClipper(rect.height / scale),
              // Over its small card at first, which shows through until the card is there.
              child: Opacity(opacity: Curves.easeOut.transform((t * 2).clamp(0.0, 1.0)), child: child),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return overlayDismissScope(
      enabled: true,
      // The swipe has slid the cards away already.
      onDismiss: widget.onClose,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) unawaited(_close());
        },
        // Over the grid, which shows through while the cards come and go.
        child: Material(
          key: const ValueKey<String>(CardStackView.viewKey),
          type: MaterialType.transparency,
          child: Stack(
            key: _view,
            fit: StackFit.expand,
            children: [
              FadeTransition(opacity: _curve, child: ColoredBox(color: theme.scaffoldBackgroundColor)),
              NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                // The tapped card starts at the top: the cards before it are laid out upwards
                // from there, so they need no known heights.
                child: CustomScrollView(
                  center: _center,
                  physics: const AlwaysScrollableScrollPhysics(),
                  // A card on its way from its small card is drawn outside the list's edges.
                  clipBehavior: Clip.none,
                  slivers: [
                    const SliverToBoxAdapter(child: SizedBox(height: kDictionaryCardHorizontalMargin)),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => _card(context, _first - 1 - i),
                        childCount: _first,
                      ),
                    ),
                    SliverPadding(
                      key: _center,
                      padding: const EdgeInsets.only(top: kDictionaryCardHorizontalMargin),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => _card(context, _first + i),
                          childCount: math.max(0, widget.itemCount - _first),
                        ),
                      ),
                    ),
                    // Past the end, room for the floating buttons and Apple's floating tab bar.
                    SliverToBoxAdapter(child: SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom)),
                  ],
                ),
              ),
              CardsFloatingButtons(
                opacity: _curve,
                children: [
                  widget.viewButton,
                  FloatingRoundButton(
                    key: const ValueKey<String>(CardStackView.closeKey),
                    symbol: 'xmark',
                    icon: Icons.close,
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: () => unawaited(_close()),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cuts a card at [height] from its top.
class _TopClipper extends CustomClipper<Rect> {
  const _TopClipper(this.height);

  final double height;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width, math.min(size.height, height));

  @override
  bool shouldReclip(_TopClipper oldClipper) => oldClipper.height != height;
}

/// A full card that takes the height it is given (a symbol's, a rule's) in a [CardStackView]:
/// the word card's width, a card's shape, never taller than most of the screen.
class CardStackItem extends StatelessWidget {
  const CardStackItem({super.key, required this.child});

  final Widget child;

  static const aspect = 1.4;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, 520.0);
        final height = math.min(dictionaryCardContentWidth(width) * aspect, screen.height * 0.7);
        return Padding(
          padding: dictionaryCardRowPadding(),
          // The room past the last card clears the bottom bar; a card keeps none of its own,
          // so the cards lie as close as the word cards.
          child: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: MediaQuery.removePadding(context: context, removeBottom: true, child: child),
            ),
          ),
        );
      },
    );
  }
}
