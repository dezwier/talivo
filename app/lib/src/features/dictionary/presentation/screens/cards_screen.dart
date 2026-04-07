import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/dictionary_screen.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shell for the bottom-nav "Cards" tab: header plus [DictionaryScreen] in compact hub layout.
///
/// Lives under the dictionary feature because it is primarily a wrapper around the dictionary
/// UI (card list / topic islands), not a separate domain area.
class CardsScreen extends StatefulWidget {
  /// When false, child screens defer heavy loads until this tab is selected.
  final bool isCurrentTab;
  final bool forceInitialLoad;
  final void Function()? onNavigateToProfile;

  const CardsScreen({
    super.key,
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
  final ValueNotifier<int?> _filteredCardCount = ValueNotifier<int?>(null);

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _filteredCardCount.dispose();
    super.dispose();
  }

  /// Scrolls Cards content to top when relevant.
  void scrollToTop() {
    _dictionaryKey.currentState?.scrollToTop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(
          title: l10n.navCards,
          description: l10n.cardsScreenDescription,
          icon: Icons.view_carousel_rounded,
        ),
        Expanded(
          child: DictionaryScreen(
            key: _dictionaryKey,
            isCurrentTab: widget.isCurrentTab,
            forceInitialLoad: widget.forceInitialLoad,
            compactHubLayout: true,
            filteredCardCountNotifier: _filteredCardCount,
            onNavigateToProfile: widget.onNavigateToProfile,
          ),
        ),
      ],
    );
  }
}
