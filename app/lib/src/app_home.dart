import 'dart:async';

import 'package:lfd_notifications/lfd_notifications.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/core/api/app_session.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/course/presentation/screens/theory_cards_screen.dart';
import 'package:archipelago/src/features/symbols/presentation/screens/symbol_cards_screen.dart';
import 'package:archipelago/src/features/symbols/presentation/screens/symbols_screen.dart';
import 'package:archipelago/src/features/learn/presentation/screens/learn_tab_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/flashcard_exports_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/flashcard_exports_sheet.dart';
import 'package:archipelago/src/features/profile/presentation/screens/language_onboarding_screen.dart';
import 'package:archipelago/src/features/profile/presentation/screens/profile_screen.dart';
import 'package:archipelago/src/features/profile/data/trophy_service.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophy_detail_drawer.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_language_availability.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/study_mode_provider.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/app_splash_screen.dart';
import 'package:archipelago/src/common_widgets/info_drawer.dart';
import 'package:archipelago/src/common_widgets/kind_suggestion_coordinator.dart';
import 'package:archipelago/src/common_widgets/learning_language_app_bar_menu.dart';
import 'package:archipelago/src/common_widgets/notification_bell.dart';
import 'package:archipelago/src/common_widgets/offline_symbol.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/common_widgets/learning_language_picker.dart';
import 'package:archipelago/src/common_widgets/study_mode_switch.dart';
import 'package:archipelago/src/common_widgets/study_mode_edge_swipe.dart';
import 'package:archipelago/src/app_home_bar_title.dart';
import 'package:archipelago/src/study_mode_tab_slot.dart';
import 'package:archipelago/src/app_home_push_route.dart';
import 'package:archipelago/src/common_widgets/apple_glass.dart';
import 'package:archipelago/src/common_widgets/top_app_bar.dart';
import 'package:archipelago/src/common_widgets/top_edge_fade.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/app_home_glass_tab_bar.dart';
import 'package:archipelago/src/features/shared/data/app_tour_store.dart';
import 'package:archipelago/src/features/dictionary/presentation/cards_list_settled.dart';
import 'package:archipelago/src/features/learn/domain/lesson_scenario.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/learn_hub_tour_keys.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart';
import 'package:archipelago/src/core/logging/startup_trace.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

part 'app_home_state.dart';
part 'app_home_auth_bootstrap_coordinator.dart';
part 'app_home_push_coordinator.dart';
part 'app_home_tour_coordinator.dart';

enum _StartupPreloadPhase { idle, initial, stage1, stage2 }

/// Home content for route `/`: tab navigation, drawers, and main screens.
class TalivoAppHome extends StatefulWidget {
  const TalivoAppHome({super.key});

  @override
  State<TalivoAppHome> createState() => _TalivoAppHomeState();
}
