import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/symbols/data/symbols_service.dart';
import 'package:archipelago/src/features/symbols/domain/symbol_card.dart';
import 'package:archipelago/src/features/symbols/presentation/controllers/symbols_controller.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_flip_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_board_tile.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The Cards tab in Symbols mode: every symbol of the learning language, deck after deck in the
/// rows they are taught in. A symbol learned shows clearly (a dot when it is due, a check when
/// mastered), one not learned yet faintly. The view button goes round what every tile shows
/// ([SymbolsView]): the symbol with its sound, the symbol alone, the sound alone. A tap opens the
/// symbols' full cards at that one ([CardStackView] of [SymbolFlipCard]s), which follow the view.
/// In the two views that test (the symbol alone, the sound alone) the symbols of a kind stand in
/// a new random order each time the view is picked, so their place gives nothing away.
class SymbolCardsScreen extends StatefulWidget {
  const SymbolCardsScreen({super.key, this.isCurrentTab = true, this.service = const SymbolsService()});

  /// When false, the symbols are not loaded until the tab is first shown.
  final bool isCurrentTab;
  final SymbolsService service;

  static const listKey = 'symbol-cards-list';
  static const failedKey = 'symbol-cards-failed';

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
    // Cards left open would keep Back for themselves on the other tabs.
    if (!widget.isCurrentTab && oldWidget.isCurrentTab) _open = null;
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

  /// The symbol whose full card was opened ([SymbolCard.key]): the full cards show over the grid.
  String? _open;
  final CardGridAnchors<String> _tileAnchors = CardGridAnchors<String>();

  /// The board's symbols in the order the grid shows them: as taught, in every view.
  List<SymbolCard> _inOrder(SymbolBoard board) => [
        for (final deck in board.decks)
          for (final groups in _kinds(deck).values)
            for (final (_, group) in groups) ...group.symbols,
      ];

  /// A deck's rows kind after kind (the basic ones, the voiced ones, the combinations), each
  /// with its place in the deck.
  static Map<String, List<(int, SymbolGroup)>> _kinds(SymbolDeck deck) {
    final kinds = <String, List<(int, SymbolGroup)>>{};
    for (final (index, group) in deck.groups.indexed) {
      kinds.putIfAbsent(group.kind, () => []).add((index, group));
    }
    return kinds;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, SymbolsView.instance]),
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
                  for (final (index, deck) in board.decks.indexed) ..._deck(context, l10n, board, index, deck),
                ],
              ),
            ),
            CardsFloatingButtons(covered: _open != null, children: const [SymbolsViewButton()]),
            if (_open != null) _fullCards(board),
          ],
        );
      },
    );
  }

  Widget _fullCards(SymbolBoard board) {
    final cards = _inOrder(board);
    final view = SymbolsView.instance.value;
    return CardStackView(
      viewButton: const SymbolsViewButton(),
      itemCount: cards.length,
      initialIndex: cards.indexWhere((card) => card.key == _open),
      onClose: () => setState(() => _open = null),
      // The decks' rows are not all as long: a symbol the grid has not built is not reached.
      tiles: _tileAnchors.tiles(
        [for (final card in cards) card.key],
        rows: false,
        radius: 14,
        build: (context, key) => LayoutBuilder(
          builder: (context, box) => SymbolBoardTile(
            board: board,
            card: cards.firstWhere((card) => card.key == key),
            height: box.maxHeight,
            onTap: null,
          ),
        ),
      ),
      itemBuilder: (context, index) {
        final card = cards[index];
        return CardStackItem(
          child: SymbolFlipCard(
            key: ValueKey<String>('${card.key}|${view.name}'),
            card: card,
            learningLanguage: board.learningLanguage,
            look: SymbolCardLook.of(board, card),
            // Several are built at once: none speaks until it is turned or its button is tapped.
            sayOnOpen: false,
            // The explanation first, the script alone, or the sound alone to recall it from.
            firstSide: view == SymbolsViewMode.both ? SymbolCardSide.explanation : SymbolCardSide.immersion,
            test: view == SymbolsViewMode.sound,
          ),
        );
      },
    );
  }

  /// A deck: its name and count, then its symbols kind after kind (the basic ones, the voiced
  /// ones, the combinations), each kind a grid as wide as the screen.
  List<Widget> _deck(BuildContext context, AppLocalizations l10n, SymbolBoard board, int deckIndex, SymbolDeck deck) {
    final theme = Theme.of(context);
    final all = deck.symbols.toList();
    final learned = all.where((card) => card.inDeck).length;
    final kinds = _kinds(deck);
    final columns = SymbolBoardTile.columnsFor(board);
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
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: _grid(context, board, _rows(groups, columns), columns),
        ),
    ];
  }

  /// The rows of one kind: a row taught together on a row of its own (a longer one goes on).
  List<List<(int, SymbolCard)>> _rows(List<(int, SymbolGroup)> groups, int columns) {
    final rows = <List<(int, SymbolCard)>>[];
    for (final item in [
      for (final (groupIndex, group) in groups)
        for (final card in group.symbols) (groupIndex, card),
    ]) {
      final last = rows.isEmpty ? null : rows.last;
      if (last == null || last.length == columns || last.first.$1 != item.$1) {
        rows.add([item]);
      } else {
        last.add(item);
      }
    }
    return rows;
  }

  Widget _grid(BuildContext context, SymbolBoard board, List<List<(int, SymbolCard)>> rows, int columns) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = SymbolBoardTile.heightFor(constraints.maxWidth, columns);
        return Column(
          children: [
            for (final (index, cards) in rows.indexed)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : SymbolBoardTile.gap),
                child: CardTileRow(
                  columns: columns,
                  height: height,
                  spacing: SymbolBoardTile.gap,
                  children: [
                    for (final (_, card) in cards)
                      _tileAnchors.anchor(
                        card.key,
                        SymbolBoardTile(
                          key: ValueKey<String>(SymbolCardsScreen.tileKey(card.key)),
                          board: board,
                          card: card,
                          height: height,
                          onTap: () => setState(() => _open = card.key),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  /// A learned symbol's colour strength ([SymbolBoardTile.tintStrength]).
  static double tintStrength(SymbolCard card, int graduationBin) => SymbolBoardTile.tintStrength(card, graduationBin);
}
