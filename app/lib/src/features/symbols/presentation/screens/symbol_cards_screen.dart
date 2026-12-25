import 'dart:async';
import 'dart:math' as math;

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
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_card_art.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_flip_card.dart';
import 'package:archipelago/src/features/symbols/presentation/widgets/symbol_tile.dart';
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

  /// The shuffle's seed, fixed (tests).
  @visibleForTesting
  static int? debugShuffleSeed;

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
    SymbolsView.instance.addListener(_reshuffle);
    scheduleMicrotask(_syncPair);
  }

  /// The random order of the test views: another one each time the view changes.
  int _seed = math.Random().nextInt(1 << 30);

  void _reshuffle() => _seed = math.Random().nextInt(1 << 30);

  bool get _shuffled => SymbolsView.instance.value != SymbolsViewMode.both;

  /// A kind's symbols in the order shown, each with the row it is taught in: the taught order,
  /// or a random one in the views that test.
  List<(int, SymbolCard)> _ordered(int deckIndex, String kind, List<(int, SymbolGroup)> groups) {
    final cards = [
      for (final (groupIndex, group) in groups)
        for (final card in group.symbols) (groupIndex, card),
    ];
    if (_shuffled) {
      cards.shuffle(math.Random(Object.hash(SymbolCardsScreen.debugShuffleSeed ?? _seed, deckIndex, kind)));
    }
    return cards;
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
    SymbolsView.instance.removeListener(_reshuffle);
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

  /// The board's symbols in the order the grid shows them.
  List<SymbolCard> _inOrder(SymbolBoard board) => [
        for (final (deckIndex, deck) in board.decks.indexed)
          for (final MapEntry(key: kind, value: groups) in _kinds(deck).entries)
            for (final (_, card) in _ordered(deckIndex, kind, groups)) card,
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
            const CardsFloatingButtons(children: [SymbolsViewButton()]),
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
    final columns = _columns(board);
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
      for (final MapEntry(key: kind, value: groups) in kinds.entries)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: _grid(context, board, deckIndex, _rows(deckIndex, kind, groups, columns), columns),
        ),
    ];
  }

  /// How many symbols stand across, the same for every deck so every box is as wide: as many as
  /// the first row taught (a, i, u, e, o: five; an Amharic letter's vowel orders: seven). A row
  /// with fewer ends before the right edge.
  static int _columns(SymbolBoard board) {
    final first = board.decks.isEmpty || board.decks.first.groups.isEmpty ? 5 : board.decks.first.groups.first.symbols.length;
    return first > 7 ? 5 : first.clamp(3, 7);
  }

  /// The rows of one kind: a row taught together on a row of its own (a longer one goes on); in
  /// a random order, full rows.
  List<List<(int, SymbolCard)>> _rows(int deckIndex, String kind, List<(int, SymbolGroup)> groups, int columns) {
    final ordered = _ordered(deckIndex, kind, groups);
    final rows = <List<(int, SymbolCard)>>[];
    for (final item in ordered) {
      final last = rows.isEmpty ? null : rows.last;
      if (last == null || last.length == columns || (!_shuffled && last.first.$1 != item.$1)) {
        rows.add([item]);
      } else {
        last.add(item);
      }
    }
    return rows;
  }

  Widget _grid(BuildContext context, SymbolBoard board, int deckIndex, List<List<(int, SymbolCard)>> rows, int columns) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = CardTileRow.cellWidth(constraints.maxWidth, columns, spacing: _gap).clamp(56.0, 76.0);
        return Column(
          children: [
            for (final (index, cards) in rows.indexed)
              Padding(
                padding: EdgeInsets.only(top: index == 0 ? 0 : _gap),
                child: CardTileRow(
                  columns: columns,
                  height: height,
                  spacing: _gap,
                  children: [
                    for (final (groupIndex, card) in cards) _tile(context, board, card, height, deckIndex, groupIndex),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  static const _gap = 8.0;

  /// How strongly a learned symbol's box takes its card's colour: faint in the first bin, more
  /// with every bin, the full colour once mastered.
  static double tintStrength(SymbolCard card, int graduationBin) {
    if (!card.inDeck) return 0;
    if (card.graduated) return 1;
    final steps = (graduationBin - 1).clamp(1, 99);
    return 0.10 + 0.45 * ((card.leitnerBin - 1).clamp(0, steps) / steps);
  }

  Widget _tile(BuildContext context, SymbolBoard board, SymbolCard card, double height, int deckIndex, int groupIndex) {
    final strength = tintStrength(card, board.leitner.graduationBin);
    final colour = SymbolCardArt(deckIndex: deckIndex, groupIndex: groupIndex).palette.background;
    final view = SymbolsView.instance.value;
    return SymbolTile(
      key: ValueKey<String>(SymbolCardsScreen.tileKey(card.key)),
      card: card,
      size: height,
      expand: true,
      dimmed: !card.inDeck,
      showSymbol: view != SymbolsViewMode.sound,
      showSound: view != SymbolsViewMode.symbol,
      tint: strength > 0 ? colour.withValues(alpha: strength) : null,
      badge: _badge(context, card),
      onTap: () => setState(() => _open = card.key),
    );
  }

  Widget? _badge(BuildContext context, SymbolCard card) {
    final scheme = Theme.of(context).colorScheme;
    // On its full colour the check is drawn in the box's own ink ([SymbolTile]).
    if (card.graduated) return const Icon(Icons.check_circle_rounded, size: 13);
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
