import 'dart:async';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/hydrating_filter_sheet_modal.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/learn_controller.dart';
import 'package:archipelago/src/features/learn/presentation/learn_due_count_refresh.dart';
import 'package:archipelago/src/features/learn/presentation/learn_workout_refresh_policy.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/leitner_bin_chrome.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_start_snapshot.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_screen_leitner_interval_formatter.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_filter_script_trailing.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/topics/presentation/coordinators/default_filter_sheet_topic_actions_delegate.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_dictionary_user_id.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/lesson_counts_summary.dart';
import 'package:archipelago/src/common_widgets/overlay_dismiss_swipe.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';
import 'package:archipelago/src/features/shared/services/lesson_completion_notifier.dart';
import 'package:archipelago/src/features/shared/services/user_language_transition.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/common_widgets/dictionary_cards_drawer.dart';
import 'package:archipelago/src/core/logging/startup_trace.dart';
part 'learn_screen_state.dart';
part 'learn_screen_listeners.dart';
part 'learn_screen_leitner_extension.dart';
part 'learn_screen_bootstrap_coordinator.dart';
part 'learn_screen_filter_prefs_coordinator.dart';
part 'learn_screen_lesson_lifecycle_coordinator.dart';
part 'learn_screen_filter_sheet.dart';
part 'learn_screen_refresh_coordinator.dart';
part 'learn_screen_workout_refresh_coordinator.dart';

class LearnScreen extends StatefulWidget {
  /// When false, initial data load is deferred until the tab is first shown (reduces API calls on app start).
  final bool isCurrentTab;
  final bool forceInitialLoad;
  final void Function()? onNavigateToProfile;

  /// When true, the Learn [ScreenHeader] is omitted (Cards hub supplies chrome).
  final bool omitScreenHeader;

  /// Optional Cards hub greeting + My cards card, scrolled with the learn hub.
  final Widget? hubHeader;

  /// When set, updated with the unfiltered concept count for the My cards card.
  final ValueNotifier<int?>? totalCardCountNotifier;

  /// Bumped to start the Learn tutorial from the Cards header Tips control.
  final int tutorialRunId;

  /// Highlight target for the Cards hub "My cards" step, when present.
  final GlobalKey? tutorialMyCardsKey;

  final int? singleConceptLessonRequestId;
  final int singleConceptLessonRequestKey;
  final VoidCallback? onSingleConceptLessonRequestConsumed;

  const LearnScreen({
    super.key,
    this.isCurrentTab = true,
    this.forceInitialLoad = false,
    this.onNavigateToProfile,
    this.omitScreenHeader = false,
    this.hubHeader,
    this.totalCardCountNotifier,
    this.tutorialRunId = 0,
    this.tutorialMyCardsKey,
    this.singleConceptLessonRequestId,
    this.singleConceptLessonRequestKey = 0,
    this.onSingleConceptLessonRequestConsumed,
  });

  @override
  State<LearnScreen> createState() => LearnScreenState();
}
