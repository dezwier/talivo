import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/dictionary_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_title_bar.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';

/// The bottom-nav "Cards" tab of Words or Phrases: your cards of that [kind], filtered on
/// their own (not Learn's filters).
class CardsScreen extends StatefulWidget {
  final CardKind kind;

  /// When false, the card list defers its first load until this tab is selected.
  final bool isCurrentTab;
  final bool forceInitialLoad;
  final void Function()? onNavigateToProfile;

  const CardsScreen({
    super.key,
    required this.kind,
    this.isCurrentTab = true,
    this.forceInitialLoad = false,
    this.onNavigateToProfile,
  });

  @override
  State<CardsScreen> createState() => CardsScreenState();
}

class CardsScreenState extends State<CardsScreen> {
  final GlobalKey<DictionaryScreenState> _dictionaryKey =
      GlobalKey<DictionaryScreenState>();
  final ValueNotifier<int?> _cardCount = ValueNotifier<int?>(null);
  bool _isCreateOpen = false;

  @override
  void dispose() {
    _cardCount.dispose();
    super.dispose();
  }

  /// Scrolls the card list back to the top.
  void scrollToTop() {
    if (_isCreateOpen) return;
    _dictionaryKey.currentState?.scrollToTop();
  }

  void _openCreate() {
    if (_isCreateOpen || !context.read<ConnectivityProvider>().isOnline) return;
    setState(() => _isCreateOpen = true);
  }

  void _dismissCreate() {
    if (!_isCreateOpen) return;
    setState(() => _isCreateOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: _isCreateOpen,
          child: DictionaryScreen(
            key: _dictionaryKey,
            kind: widget.kind,
            isCurrentTab: widget.isCurrentTab,
            forceInitialLoad: widget.forceInitialLoad,
            hubHeader: CardsTitleBar(cardCountListenable: _cardCount),
            filteredCardCountNotifier: _cardCount,
            onNavigateToProfile: widget.onNavigateToProfile,
            onCreatePressed: _openCreate,
          ),
        ),
        if (_isCreateOpen)
          GenerateFlashcardsScreen(
            kind: widget.kind,
            onNavigateToProfile: widget.onNavigateToProfile,
            onNavigateToCards: _dismissCreate,
            onDismiss: _dismissCreate,
          ),
      ],
    );
  }
}
