import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/features/community/presentation/widgets/language_learners_tab.dart';
import 'package:archipelago/src/features/community/presentation/widgets/topic_islands_tab.dart';

class CommunityScreen extends StatelessWidget {
  const CommunityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        body: Column(
          children: [
            const ScreenHeader(
              title: 'Community',
              description: 'Discover language learners and explore public topic islands shared by the community.',
              icon: Icons.people_rounded,
            ),
            // Tab bar
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                    width: 1,
                  ),
                ),
              ),
              child: TabBar(
                tabs: const [
                  Tab(
                    icon: Icon(Icons.people_outline),
                    text: 'Language Learners',
                  ),
                  Tab(
                    icon: Icon(Icons.public_outlined),
                    text: 'Topic Islands',
                  ),
                ],
                labelColor: Theme.of(context).colorScheme.primary,
                unselectedLabelColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                indicatorColor: Theme.of(context).colorScheme.primary,
              ),
            ),
            // Tab views
            const Expanded(
              child: TabBarView(
                children: [
                  LanguageLearnersTab(),
                  TopicIslandsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

