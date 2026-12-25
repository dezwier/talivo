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

  static const viewKey = 'card-stack-view';
  static const closeKey = 'card-stack-close';

  @override
  State<CardStackView> createState() => _CardStackViewState();
}

class _CardStackViewState extends State<CardStackView> {
  final _center = GlobalKey();
  late final int _first = widget.initialIndex.clamp(0, math.max(0, widget.itemCount - 1));

  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 800) widget.onNearEnd?.call();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return overlayDismissScope(
      enabled: true,
      onDismiss: widget.onClose,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) widget.onClose();
        },
        // No fade in: the grid stays until the cards' first frame is drawn, with no blank between.
        child: Material(
          key: const ValueKey<String>(CardStackView.viewKey),
          color: theme.scaffoldBackgroundColor,
          child: Stack(
            fit: StackFit.expand,
            children: [
              NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                // The tapped card starts at the top: the cards before it are laid out upwards
                // from there, so they need no known heights.
                child: CustomScrollView(
                  center: _center,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    const SliverToBoxAdapter(child: SizedBox(height: kDictionaryCardHorizontalMargin)),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => widget.itemBuilder(context, _first - 1 - i),
                        childCount: _first,
                      ),
                    ),
                    SliverPadding(
                      key: _center,
                      padding: const EdgeInsets.only(top: kDictionaryCardHorizontalMargin),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => widget.itemBuilder(context, _first + i),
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
                children: [
                  widget.viewButton,
                  FloatingRoundButton(
                    key: const ValueKey<String>(CardStackView.closeKey),
                    symbol: 'xmark',
                    icon: Icons.close,
                    tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                    onPressed: widget.onClose,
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
