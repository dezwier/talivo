import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topics_tab_content.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class TopicsScreen extends StatelessWidget {
  const TopicsScreen({super.key});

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
          // Content
          const Expanded(
            child: TopicsTabContent(),
          ),
        ],
      ),
    );
  }
}

