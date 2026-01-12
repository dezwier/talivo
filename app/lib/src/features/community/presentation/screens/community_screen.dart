import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab.dart';

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const ScreenHeader(
            title: 'Community',
            description: 'Discover language learners in the community.',
            icon: Icons.people_rounded,
          ),
          // Content
          const Expanded(
            child: LanguageLearnersTab(),
          ),
        ],
      ),
    );
  }
}

