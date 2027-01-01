import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/learn/presentation/screens/learn_screen.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_header.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The bottom-nav "Learn" tab of one [kind] of cards (Words or Phrases): greeting and Tips above
/// the Learn hub.
class LearnTabScreen extends StatefulWidget {
  final CardKind kind;

  /// When false, the hub defers heavy loads until this tab is selected.
  final bool isCurrentTab;
  final bool forceInitialLoad;
  final void Function()? onNavigateToProfile;
  final int? singleConceptLessonRequestId;
  final int singleConceptLessonRequestKey;
  final VoidCallback? onSingleConceptLessonRequestConsumed;

  const LearnTabScreen({
    super.key,
    required this.kind,
    this.isCurrentTab = true,
    this.forceInitialLoad = false,
    this.onNavigateToProfile,
    this.singleConceptLessonRequestId,
    this.singleConceptLessonRequestKey = 0,
    this.onSingleConceptLessonRequestConsumed,
  });

  @override
  State<LearnTabScreen> createState() => LearnTabScreenState();
}

class LearnTabScreenState extends State<LearnTabScreen> {
  final GlobalKey<LearnScreenState> _learnKey = GlobalKey<LearnScreenState>();
  int _tutorialRunId = 0;

  @override
  void initState() {
    super.initState();
    if (widget.isCurrentTab) _sendLanguageChange();
  }

  @override
  void didUpdateWidget(covariant LearnTabScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCurrentTab && !oldWidget.isCurrentTab) _sendLanguageChange();
  }

  /// A change of languages that waits holds back New and Review: it is tried again when the hub shows.
  void _sendLanguageChange() => unawaited(context.read<AuthProvider>().sendLanguageChange());

  /// Scrolls the Learn hub back to the top.
  void scrollToTop() => _learnKey.currentState?.scrollToTop();

  /// Loads the hub's due counts again, when it shows.
  void refreshDueCounts() => _learnKey.currentState?.refreshDueCounts();

  @override
  Widget build(BuildContext context) {
    return LearnScreen(
      key: _learnKey,
      kind: widget.kind,
      omitScreenHeader: true,
      hubHeader: LearnHubHeader(
        onTipsPressed: () => setState(() => _tutorialRunId++),
        tipsTooltip: AppLocalizations.of(context)!.learnHowToUseLearn,
      ),
      tutorialRunId: _tutorialRunId,
      isCurrentTab: widget.isCurrentTab,
      forceInitialLoad: widget.forceInitialLoad,
      onNavigateToProfile: widget.onNavigateToProfile,
      singleConceptLessonRequestId: widget.singleConceptLessonRequestId,
      singleConceptLessonRequestKey: widget.singleConceptLessonRequestKey,
      onSingleConceptLessonRequestConsumed:
          widget.onSingleConceptLessonRequestConsumed,
    );
  }
}
