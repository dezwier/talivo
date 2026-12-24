import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbols_controller.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_card_overlay.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Cards tab in Symbols mode: every symbol of the learning language, deck after deck in the
/// rows they are taught in. A symbol learned shows clearly (a dot when it is due, a check when
/// mastered), one not learned yet faintly. A toggle at the top picks the side the grid shows:
/// explanation (the symbol and its sound) or immersion (the symbol alone). A tap opens the
/// symbol's card over the grid, as a rule's card opens ([SymbolFlipCard]).
class SymbolCardsScreen extends StatefulWidget {
  const SymbolCardsScreen({super.key, this.isCurrentTab = true, this.service = const SymbolsService()});

  /// When false, the symbols are not loaded until the tab is first shown.
  final bool isCurrentTab;
  final SymbolsService service;

  static const listKey = 'symbol-cards-list';
  static const failedKey = 'symbol-cards-failed';
  static const viewToggleKey = 'symbol-cards-view-toggle';

  static String tileKey(String key) => 'symbol-cards-tile-$key';

  @override
  State<SymbolCardsScreen> createState() => SymbolCardsScreenState();
}

class SymbolCardsScreenState extends State<SymbolCardsScreen> {
  final ScrollController _scrollController = ScrollController();
  late final SymbolsController _controller = SymbolsController(service: widget.service);
  late final AuthProvider _auth;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _auth.addListener(_syncPair);
    scheduleMicrotask(_syncPair);
  }

  @override
  void didUpdateWidget(covariant SymbolCardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) scheduleMicrotask(_resume);
    // A card left open would keep Back for itself on the other tabs.
    if (!widget.isCurrentTab && oldWidget.isCurrentTab) _reading = null;
  }

  @override
  void dispose() {
    _auth.removeListener(_syncPair);
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Lessons may have moved the bins meanwhile.
  void _resume() {
    if (!mounted || !widget.isCurrentTab) return;
    final user = _auth.currentUser;
    unawaited(_controller.resume(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  void _syncPair() {
    if (!mounted) return;
    final user = _auth.currentUser;
    if (!widget.isCurrentTab) {
      _controller.forgetUnless(user?.id);
      return;
    }
    unawaited(_controller.setPair(
      userId: user?.id,
      nativeLanguage: user?.langNative,
      learningLanguage: user?.langLearning,
    ));
  }

  /// Scrolls back to the first symbol when the tab is reselected.
  void scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  }

  /// The grid shows the explanation side of each symbol (the symbol and its sound) or, with
  /// this off, the immersion side (the symbol alone): the learner recalls the sound, then taps.
  bool _showSounds = true;

  /// The symbol whose card is open over the grid.
  SymbolCard? _reading;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final board = _controller.board;
        if (board == null && _controller.failed) {
          return Center(
            key: const ValueKey<String>(SymbolCardsScreen.failedKey),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_off_rounded, size: 40, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(height: 12),
                Text(l10n.symbolsLoadFailed, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 16),
                OutlinedButton(onPressed: () => unawaited(_controller.refresh()), child: Text(l10n.commonRetry)),
              ],
            ),
          );
        }
        if (board == null) return const Center(child: CircularProgressIndicator());
        return Stack(
          fit: StackFit.expand,
          children: [
            AppRefreshIndicator(
              onRefresh: _controller.refresh,
              child: ListView(
                key: const ValueKey<String>(SymbolCardsScreen.listKey),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                children: [
                  if (board.symbols.isNotEmpty) _viewToggle(context, board.symbols.first),
                  for (final deck in board.decks) ..._deck(context, l10n, deck),
                ],
              ),
            ),
            SymbolCardOverlay(card: _reading, board: board, onClose: () => setState(() => _reading = null)),
          ],
        );
      },
    );
  }

  /// A deck: its name and count, then its symbols kind after kind (the basic ones, the voiced
  /// ones, the combinations), each kind a grid as wide as the screen.
  List<Widget> _deck(BuildContext context, AppLocalizations l10n, SymbolDeck deck) {
    final theme = Theme.of(context);
    final all = deck.symbols.toList();
    final learned = all.where((card) => card.inDeck).length;
    final kinds = <String, List<SymbolGroup>>{};
    for (final group in deck.groups) {
      kinds.putIfAbsent(group.kind, () => []).add(group);
    }
    return [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(deck.name, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            ),
            Text(
              l10n.symbolCardsLearned(learned, all.length),
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      for (final groups in kinds.values)
        Padding(padding: const EdgeInsets.only(top: 10), child: _grid(context, groups)),
    ];
  }

  /// Which side the grid shows, said with the first symbol itself: "あ" or "あ a".
  Widget _viewToggle(BuildContext context, SymbolCard sample) => Align(
        alignment: Alignment.centerRight,
        child: SegmentedButton<bool>(
          key: const ValueKey<String>(SymbolCardsScreen.viewToggleKey),
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [
            ButtonSegment(value: false, label: Text(sample.symbol)),
            ButtonSegment(value: true, label: Text('${sample.symbol}  ${sample.sound}')),
          ],
          selected: {_showSounds},
          onSelectionChanged: (picked) => setState(() => _showSounds = picked.first),
        ),
      );

  static const _gap = 8.0;

  /// The symbols of one kind in rows that fill the width: five across, as the rows they are
  /// taught in (a, i, u, e, o), or three across where every row has three (kya, kyu, kyo).
  Widget _grid(BuildContext context, List<SymbolGroup> groups) {
    final cards = [for (final group in groups) ...group.symbols];
    final columns = groups.every((group) => group.symbols.length == 3) ? 3 : 5;
    return LayoutBuilder(
      builder: (context, constraints) {
        final cell = (constraints.maxWidth - _gap * (columns - 1)) / columns;
        final height = cell.clamp(56.0, 76.0);
        return Column(
          children: [
            for (var start = 0; start < cards.length; start += columns)
              Padding(
                padding: EdgeInsets.only(top: start == 0 ? 0 : _gap),
                child: Row(
                  children: [
                    for (var i = start; i < start + columns; i++) ...[
                      if (i > start) const SizedBox(width: _gap),
                      Expanded(child: i < cards.length ? _tile(context, cards[i], height) : const SizedBox.shrink()),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _tile(BuildContext context, SymbolCard card, double height) => SymbolTile(
        key: ValueKey<String>(SymbolCardsScreen.tileKey(card.key)),
        card: card,
        size: height,
        expand: true,
        showSound: _showSounds,
        dimmed: !card.inDeck,
        badge: _badge(context, card),
        onTap: () => setState(() => _reading = card),
      );

  Widget? _badge(BuildContext context, SymbolCard card) {
    final scheme = Theme.of(context).colorScheme;
    if (card.graduated) return Icon(Icons.check_circle_rounded, size: 13, color: scheme.primary);
    if (card.inDeck && card.due) {
      return Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: scheme.tertiary, shape: BoxShape.circle),
      );
    }
    return null;
  }
}
