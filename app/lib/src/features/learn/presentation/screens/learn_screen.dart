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
import 'package:archipelago/src/features/learn/presentation/learn_workout_refresh_policy.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_start_widget.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_start_snapshot.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/common/exercise_carousel_widget.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_filter_script_trailing.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/lesson_report_card_widget.dart';
import 'package:archipelago/src/features/topics/presentation/coordinators/default_filter_sheet_topic_actions_delegate.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_dictionary_user_id.dart';
import 'package:archipelago/src/common_widgets/app_refresh_indicator.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/learn/data/learn_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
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
part 'learn_screen_leitner_interval_formatter.dart';

class LearnScreen extends StatefulWidget {
  /// When false, initial data load is deferred until the tab is first shown (reduces API calls on app start).
  final bool isCurrentTab;
  final bool forceInitialLoad;
  final void Function()? onNavigateToProfile;

  /// When true, the Learn [ScreenHeader] is omitted (Cards hub supplies chrome).
  final bool omitScreenHeader;

  /// When set, replaces the hub [ListView] so the parent can compose Learn
  /// above topic decks / the dictionary list in one scroll view.
  final Widget Function(
    BuildContext context,
    Widget learnHub,
    RefreshCallback onLearnRefresh,
  )? hubBuilder;

  /// Opens the create-card flow from the Learn hub Create button.
  final VoidCallback? onCreatePressed;

  final int? singleConceptLessonRequestId;
  final int singleConceptLessonRequestKey;
  final VoidCallback? onSingleConceptLessonRequestConsumed;

  const LearnScreen({
    super.key,
    this.isCurrentTab = true,
    this.forceInitialLoad = false,
    this.onNavigateToProfile,
    this.omitScreenHeader = false,
    this.hubBuilder,
    this.onCreatePressed,
    this.singleConceptLessonRequestId,
    this.singleConceptLessonRequestKey = 0,
    this.onSingleConceptLessonRequestConsumed,
  });

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}
