import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/cefr_hub_track.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/dictionary_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/cards_hub_tab_bar.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_screen.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Shell for the bottom-nav "Cards" tab: Learn hub and dictionary as two tabs.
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
  final GlobalKey<LearnScreenState> _learnKey = GlobalKey<LearnScreenState>();
  final ValueNotifier<int?> _filteredCardCount = ValueNotifier<int?>(null);
  CardsHubTab _selectedTab = CardsHubTab.learn;
  bool _isCreateOpen = false;
  int _learnTutorialRunId = 0;

  @override
  void dispose() {
    _filteredCardCount.dispose();
    super.dispose();
  }

  /// Scrolls the visible Cards sub-tab back to the top.
  void scrollToTop() {
    if (_isCreateOpen) return;
    switch (_selectedTab) {
      case CardsHubTab.learn:
        _learnKey.currentState?.scrollToTop();
      case CardsHubTab.myCards:
        _dictionaryKey.currentState?.scrollToTop();
    }
  }

  void _openCreate() {
    if (_isCreateOpen) return;
    setState(() => _isCreateOpen = true);
  }

  void _dismissCreate() {
    if (!_isCreateOpen) return;
    setState(() => _isCreateOpen = false);
  }

  void _selectTab(CardsHubTab tab) {
    if (_selectedTab == tab) return;
    setState(() => _selectedTab = tab);
  }

  @override
  void didUpdateWidget(covariant CardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.singleConceptLessonRequestKey !=
            oldWidget.singleConceptLessonRequestKey &&
        widget.singleConceptLessonRequestId != null) {
      _selectedTab = CardsHubTab.learn;
    }
  }

  Widget _hubHeader({
    required bool showGreeting,
    required VoidCallback onTipsPressed,
    required String tipsTooltip,
  }) {
    return CardsHubHeader(
      selected: _selectedTab,
      onChanged: _selectTab,
      showGreeting: showGreeting,
      onTipsPressed: onTipsPressed,
      tipsTooltip: tipsTooltip,
      trackSection: const CefrHubTrack(kind: CefrTrackKind.vocabulary),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: _isCreateOpen || _selectedTab != CardsHubTab.learn,
          child: LearnScreen(
            key: _learnKey,
            omitScreenHeader: true,
            hubHeader: _isCreateOpen
                ? null
                : _hubHeader(
                    showGreeting: true,
                    onTipsPressed: () {
                      setState(() => _learnTutorialRunId++);
                    },
                    tipsTooltip:
                        AppLocalizations.of(context)!.learnHowToUseLearn,
                  ),
            tutorialRunId: _learnTutorialRunId,
            isCurrentTab: widget.isCurrentTab,
            forceInitialLoad: widget.forceInitialLoad,
            onNavigateToProfile: widget.onNavigateToProfile,
            singleConceptLessonRequestId: widget.singleConceptLessonRequestId,
            singleConceptLessonRequestKey: widget.singleConceptLessonRequestKey,
            onSingleConceptLessonRequestConsumed:
                widget.onSingleConceptLessonRequestConsumed,
          ),
        ),
        Offstage(
          offstage: _isCreateOpen || _selectedTab != CardsHubTab.myCards,
          child: DictionaryScreen(
            key: _dictionaryKey,
            isCurrentTab: widget.isCurrentTab,
            compactHubLayout: true,
            hubHeader: _isCreateOpen
                ? null
                : _hubHeader(
                    showGreeting: false,
                    onTipsPressed: () {
                      _dictionaryKey.currentState?.startDictionaryTutorial();
                    },
                    tipsTooltip: AppLocalizations.of(context)!
                        .dictionaryHowToUseDictionary,
                  ),
            deferConceptLoadUntilVisible: true,
            filteredCardCountNotifier: _filteredCardCount,
            onNavigateToProfile: widget.onNavigateToProfile,
            onCreatePressed: _openCreate,
          ),
        ),
        if (_isCreateOpen)
          GenerateFlashcardsScreen(
            onNavigateToProfile: widget.onNavigateToProfile,
            onNavigateToCards: _dismissCreate,
            onDismiss: _dismissCreate,
          ),
      ],
    );
  }
}
