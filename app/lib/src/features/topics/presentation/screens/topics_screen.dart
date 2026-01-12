import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topics_tab_content.dart';

class TopicsScreen extends StatelessWidget {
  const TopicsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Topic Islands',
            description: 'Manage your topic islands and explore topics shared by the community.',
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

