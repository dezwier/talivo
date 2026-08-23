import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/features/dictionary/data/cards_filter_sheet_prefs_store.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/dictionary_filter_sheet_trailing_host.dart';
import 'package:archipelago/src/features/shared/data/concept_filter_sheet_prefs.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_swipeable_list_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/states/dictionary_error_state.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/language_visibility_manager.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/sheets/visibility_options_sheet.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/features/shared/services/user_language_transition.dart';
import 'package:archipelago/src/features/dictionary/domain/concept_edit_permission.dart';
import 'package:archipelago/src/features/dictionary/domain/concept_topic_ids.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_display_items.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_logged_out_dummy.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/domain/topic_deck_hub_selection.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_topic_order.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_long_press.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/user_cards_data_refresh_notifier.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/dictionary_card_remote_actions.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/helpers/dictionary_screen_data_helper.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/helpers/dictionary_screen_export_helper.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/helpers/dictionary_screen_handlers.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/common_widgets/tutorial_overlay.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/dictionary/data/cards_flashcard_prefs_store.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/screens/dictionary_screen_body.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/report_content_drawer.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_topic_drawer.dart'
    show showTopicDrawer;
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_deck_chips_row.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import 'package:archipelago/src/common_widgets/load_when_visible.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/core/logging/startup_trace.dart';

part 'dictionary_screen_state.dart';
part 'dictionary_screen_state_build.dart';
part 'dictionary_screen_language_switch.dart';
part 'dictionary_screen_tutorial.dart';
part 'dictionary_screen_cards_prefs.dart';
part 'dictionary_screen_topic_strip.dart';

class DictionaryScreen extends StatefulWidget {
  final int? topicId; // Optional topic ID to filter by
  /// When false, initial data load is deferred until the tab is first shown (reduces API calls on app start).
  final bool isCurrentTab;
  final bool forceInitialLoad;

  /// Called when screen is ready so the app can open the export drawer from notifications.
  final void Function(VoidCallback openExportDrawer)? onRegisterExportDrawer;

  /// When set, login prompt (when logged out) can tap to navigate to profile tab.
  final void Function()? onNavigateToProfile;

  /// When true, omits in-body header/title row (used inside Cards hub); parent shows tabs + counters.
  final bool compactHubLayout;

  /// Optional widgets placed above the topic strip / card list (Learn hub).
  final Widget? hubHeader;

  /// Cards hub: show the All + topic deck strip above the card list.
  final bool showTopicDeckStrip;

  /// When true, do not fetch dictionary concepts until the card list is in view.
  final bool deferConceptLoadUntilVisible;

  /// Extra pull-to-refresh work (e.g. Learn Leitner) composed into the dictionary scroll.
  final RefreshCallback? onHubRefreshExtra;

  /// When set (Cards hub), updated with filtered card count for the inner tab label.
  final ValueNotifier<int?>? filteredCardCountNotifier;

  const DictionaryScreen({
    super.key,
    this.topicId,
    this.isCurrentTab = true,
    this.forceInitialLoad = false,
    this.onRegisterExportDrawer,
    this.onNavigateToProfile,
    this.compactHubLayout = false,
    this.hubHeader,
    this.showTopicDeckStrip = false,
    this.deferConceptLoadUntilVisible = false,
    this.onHubRefreshExtra,
    this.filteredCardCountNotifier,
  });

  @override
  State<DictionaryScreen> createState() => DictionaryScreenState();
}
