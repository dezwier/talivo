import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/cards/card_stack_view.dart';
import 'package:archipelago/src/common_widgets/cards/card_tile.dart';
import 'package:archipelago/src/features/shared/providers/cards_view_provider.dart';
import 'package:archipelago/src/common_widgets/cards/cards_view_button.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';
import 'package:archipelago/src/common_widgets/offline_note.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_filter_sheet.dart';
import 'package:archipelago/src/features/shared/presentation/coordinators/kept_board_coordinator.dart';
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
/// The filter button picks the decks shown, as the lessons' filter does, and their order
/// ([SymbolsSort]): as taught, or each deck shuffled into one grid.
/// In the two views that test (the symbol alone, the sound alone) the symbols of a kind stand in
/// a new random order each time the view is picked, so their place gives nothing away.
/// Without a connection the kept board's symbols show under the [OfflineNote]; nothing here changes
/// data, so every control stays.
class SymbolCardsScreen extends StatefulWidget {
  const SymbolCardsScreen({super.key, this.isCurrentTab = true, this.service = const SymbolsService()});

  /// When false, the symbols are not loaded until the tab is first shown.
  final bool isCurrentTab;
  final SymbolsService service;

  static const listKey = 'symbol-cards-list';
  static const failedKey = 'symbol-cards-failed';
  static const filterButtonKey = ValueKey<String>('symbol-cards-filter');

  static String tileKey(String key) => 'symbol-cards-tile-$key';

  @override
  State<SymbolCardsScreen> createState() => SymbolCardsScreenState();
}

class SymbolCardsScreenState extends State<SymbolCardsScreen> with KeptBoardCoordinator {
  final ScrollController _scrollController = ScrollController();
  late final SymbolsController _controller = SymbolsController(service: widget.service);
  late final AuthProvider _auth;

  @override
  SymbolsController get keptBoard => _controller;

  @override
  bool get hubInView => widget.isCurrentTab;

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

  /// The order of each deck's symbols.
  SymbolsSort _sort = SymbolsSort.course;

  /// The shuffle of [SymbolsSort.random]: a new one each time Random is picked.
  int _seed = 0;

  void _setSort(SymbolsSort sort) => setState(() {
        _sort = sort;
        if (sort == SymbolsSort.random) _seed = Random().nextInt(1 << 31);
      });

  /// A deck's symbols shuffled, the same way until Random is picked again.
  List<SymbolCard> _shuffled(SymbolDeck deck) => deck.symbols.toList()..shuffle(Random(_seed ^ deck.key.hashCode));

  void _openFilter(SymbolBoard all) => unawaited(showSymbolFilterSheet(
        context,
        decks: all.decks,
        selected: _controller.deckKeys,
        onChanged: _controller.selectDecks,
        sort: _sort,
        onSortChanged: _setSort,
      ));

  /// The board's symbols in the order the grid shows them: as taught, or each deck shuffled.
  List<SymbolCard> _inOrder(SymbolBoard board) => [
        for (final deck in board.decks)
          if (_sort == SymbolsSort.random)
            ..._shuffled(deck)
          else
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
    return ListenableBuilder(
      listenable: Listenable.merge([_controller, SymbolsView.instance]),
      builder: (context, _) {
        final all = _controller.board;
        final board = _controller.picked;
        final noBoard = noBoardNote(
          context,
          key: const ValueKey<String>(SymbolCardsScreen.failedKey),
          loadFailed: l10n.symbolsLoadFailed,
        );
        if (noBoard != null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OfflineNote(),
              Expanded(child: Center(child: SingleChildScrollView(child: noBoard))),
            ],
          );
        }
        if (board == null || all == null) return const Center(child: CircularProgressIndicator());
        return Stack(
          fit: StackFit.expand,
          children: [
            AppRefreshIndicator(
              onRefresh: _controller.refresh,
              child: CustomScrollView(
                key: const ValueKey<String>(SymbolCardsScreen.listKey),
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  const SliverToBoxAdapter(child: OfflineNote()),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
                    sliver: SliverList.list(
                      children: [
                        // The tiles keep their deck's colours of the whole board, whatever the filter leaves out.
                        for (final (index, deck) in board.decks.indexed) ..._deck(context, l10n, all, index, deck),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            CardsFloatingButtons(
              covered: _open != null,
              children: [
                FloatingRoundButton(
                  key: SymbolCardsScreen.filterButtonKey,
                  symbol: 'line.3.horizontal.decrease',
                  icon: Icons.filter_list,
                  tooltip: l10n.filterFiltersTitle,
                  badge: _controller.isFiltered,
                  onPressed: () => _openFilter(all),
                ),
                const SymbolsViewButton(),
              ],
            ),
            if (_open != null) _fullCards(all, _inOrder(board)),
          ],
        );
      },
    );
  }

  /// The full cards of [cards] (the grid's, in its order); [board] is the whole board.
  Widget _fullCards(SymbolBoard board, List<SymbolCard> cards) {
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
      if (_sort == SymbolsSort.random)
        // One grid of the deck's symbols, shuffled: no rows taught together to tell them by.
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: _grid(context, board, _rows([(0, SymbolGroup(key: '', kind: '', symbols: _shuffled(deck)))], columns), columns),
        )
      else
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
