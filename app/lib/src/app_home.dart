import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/services/push_notification_service_firebase.dart';
import 'package:archipelago/src/features/shared/providers/theme_mode_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
import 'package:archipelago/src/features/profile/presentation/screens/language_onboarding_screen.dart';
import 'package:archipelago/src/features/profile/presentation/screens/profile_screen.dart';
import 'package:archipelago/src/features/profile/data/trophy_service.dart';
import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophy_detail_drawer.dart';
import 'package:archipelago/src/features/shared/domain/task_notification.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_language_availability.dart';
import 'package:archipelago/src/features/shared/providers/splash_hold_provider.dart';
import 'package:archipelago/src/features/shared/providers/user_notification_store.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/app_splash_screen.dart';
import 'package:archipelago/src/common_widgets/info_drawer.dart';
import 'package:archipelago/src/common_widgets/learning_language_app_bar_menu.dart';
import 'package:archipelago/src/common_widgets/notification_icon_button.dart';
import 'package:archipelago/src/common_widgets/scaffold_drawer_drag_lock.dart';
import 'package:archipelago/src/common_widgets/cefr_hub_track.dart';
import 'package:archipelago/src/common_widgets/top_app_bar.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/app_home_bottom_nav.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/features/shared/data/user_service.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart';
import 'package:archipelago/src/features/community/presentation/widgets/user_profile_drawer.dart';
import 'package:archipelago/src/core/logging/startup_trace.dart';
import 'package:archipelago/src/app_home_tab_index.dart';
import 'package:archipelago/src/features/chat/data/chat_interactive_keyboard.dart';
import 'package:archipelago/src/features/chat/presentation/screens/chat_screen.dart';

part 'app_home_state.dart';
part 'app_home_auth_bootstrap_coordinator.dart';
part 'app_home_push_coordinator.dart';

enum _StartupPreloadPhase { idle, initial, stage1, stage2 }

/// Home content for route `/`: tab navigation, drawers, and main screens.
class TalivoAppHome extends StatefulWidget {
  const TalivoAppHome({super.key});

  @override
  State<TalivoAppHome> createState() => _TalivoAppHomeState();
}
