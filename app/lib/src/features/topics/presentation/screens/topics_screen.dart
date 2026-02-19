import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topics_tab_content.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class TopicsScreen extends StatelessWidget {
  /// When false, initial data load is deferred until the tab is first shown (reduces API calls on app start).
  final bool isCurrentTab;
  /// Optional content; used in tests to avoid mounting [TopicsTabContent] (which starts async timers).
  final Widget? content;
  /// When set, login prompt (when logged out) can tap to navigate to profile tab.
  final void Function()? onNavigateToProfile;

  const TopicsScreen({
    super.key,
    this.isCurrentTab = true,
    this.content,
    this.onNavigateToProfile,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          ScreenHeader(
            title: AppLocalizations.of(context)!.navTopicIslands,
            description: AppLocalizations.of(context)!.topicsScreenDescription,
            icon: Icons.folder_rounded,
          ),
          Expanded(
            child: content ?? TopicsTabContent(isCurrentTab: isCurrentTab, onNavigateToProfile: onNavigateToProfile),
          ),
        ],
      ),
    );
  }
}

