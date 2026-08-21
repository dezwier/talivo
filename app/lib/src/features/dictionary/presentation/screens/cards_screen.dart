import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/dictionary_screen.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_screen.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shell for the bottom-nav "Cards" tab: Learn hub, topic decks, and dictionary.
class CardsScreen extends StatefulWidget {
  /// When false, child screens defer heavy loads until this tab is selected.
  final bool isCurrentTab;
  final bool forceInitialLoad;
  final void Function()? onNavigateToProfile;
  final int? singleConceptLessonRequestId;
  final int singleConceptLessonRequestKey;
  final VoidCallback? onSingleConceptLessonRequestConsumed;

  const CardsScreen({
    super.key,
    this.isCurrentTab = true,
    this.forceInitialLoad = false,
    this.onNavigateToProfile,
    this.singleConceptLessonRequestId,
    this.singleConceptLessonRequestKey = 0,
    this.onSingleConceptLessonRequestConsumed,
  });

  @override
  State<CardsScreen> createState() => CardsScreenState();
}

class CardsScreenState extends State<CardsScreen> {
  final GlobalKey<DictionaryScreenState> _dictionaryKey =
      GlobalKey<DictionaryScreenState>();
  final ValueNotifier<int?> _filteredCardCount = ValueNotifier<int?>(null);
  bool _isCreateOpen = false;

  @override
  void dispose() {
    _filteredCardCount.dispose();
    super.dispose();
  }

  /// Scrolls Cards content to top when relevant.
  void scrollToTop() {
    _dictionaryKey.currentState?.scrollToTop();
  }

  void _openCreate() {
    if (_isCreateOpen) return;
    setState(() => _isCreateOpen = true);
  }

  void _dismissCreate() {
    if (!_isCreateOpen) return;
    setState(() => _isCreateOpen = false);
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
          child: Stack(
            fit: StackFit.expand,
            children: [
              Offstage(
                offstage: _isCreateOpen,
                child: LearnScreen(
                  omitScreenHeader: true,
                  isCurrentTab: widget.isCurrentTab,
                  forceInitialLoad: widget.forceInitialLoad,
                  onNavigateToProfile: widget.onNavigateToProfile,
                  singleConceptLessonRequestId:
                      widget.singleConceptLessonRequestId,
                  singleConceptLessonRequestKey:
                      widget.singleConceptLessonRequestKey,
                  onSingleConceptLessonRequestConsumed:
                      widget.onSingleConceptLessonRequestConsumed,
                  onCreatePressed: _openCreate,
                  hubBuilder: (context, learnHub, onLearnRefresh) {
                    return DictionaryScreen(
                      key: _dictionaryKey,
                      isCurrentTab: widget.isCurrentTab,
                      compactHubLayout: true,
                      deferConceptLoadUntilVisible: true,
                      showTopicDeckStrip: true,
                      onHubRefreshExtra: onLearnRefresh,
                      filteredCardCountNotifier: _filteredCardCount,
                      onNavigateToProfile: widget.onNavigateToProfile,
                      hubHeader: learnHub,
                    );
                  },
                ),
              ),
              if (_isCreateOpen)
                GenerateFlashcardsScreen(
                  onNavigateToProfile: widget.onNavigateToProfile,
                  onNavigateToCards: _dismissCreate,
                  onDismiss: _dismissCreate,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
