import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class InfoDrawer extends StatefulWidget {
  const InfoDrawer({super.key});

  @override
  State<InfoDrawer> createState() => _InfoDrawerState();
}

class _InfoDrawerState extends State<InfoDrawer> {
  @override
  Widget build(BuildContext context) {
    final topBarColor = Theme.of(context).colorScheme.primary;
    const topBarTextColor = Colors.white;
    final surfaceColor = Theme.of(context).colorScheme.surface;
    
    // Responsive drawer width: smaller on big screens, same on mobile
    final screenWidth = MediaQuery.of(context).size.width;
    final drawerWidth = kIsWeb && screenWidth > 600
        ? 400.0 // Fixed width on big screens
        : screenWidth * 0.9; // Percentage on mobile

    final chapters = [
      {
        'title': 'Create',
        'icon': Icons.add_circle_outline,
        'description': 'Create your own flashcards! Simply choose an image and caption. Optionally choose the languages the flashcard should be created for, as well as a topic island it should be part of. Created cards are added to your dictionary and can be used for learning.',
      },
      {
        'title': 'Dictionary',
        'icon': Icons.menu_book_outlined,
        'description': 'Browse and consult your flashcards. Manage, filter, view, export, etcetera. It all happens here.',
      },
      {
        'title': 'Learn',
        'icon': Icons.school_outlined,
        'description': "Learn your cards using a spaced repetition system called Leitner Bins. Upon learning a new card it will be placed in the first bin. Upon review cards will move bins based on how well you know them. The goal is to 'graduate' your cards by moving them all the way to the last bin!",
      },
      {
        'title': 'Profile',
        'icon': Icons.person_outline,
        'description': 'Manage your account settings, view your learning statistics, and customize your experience. Track your progress, set preferences, and access your personal learning dashboard.',
      },
    ];

    return Drawer(
      width: drawerWidth,
      backgroundColor: Colors.transparent,
      child: Column(
        children: [
          // Top section - uses theme primary color
          Container(
            height: kToolbarHeight + MediaQuery.of(context).padding.top,
            decoration: BoxDecoration(
              color: topBarColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 2,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top,
                left: 16.0,
                right: 16.0,
                bottom: 8.0,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Image.asset(
                        'assets/images/translate_icon.png',
                        height: 32,
                        width: 32,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'About Archipelago',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 24,
                          color: topBarTextColor,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: topBarTextColor),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
          ),
          // Content section
          Expanded(
            child: Container(
              color: surfaceColor,
              child: ListView(
                padding: const EdgeInsets.all(16.0),
                children: [
                  const SizedBox(height: 8),
                  Text(
                    'Welcome to Archipelago',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your comprehensive language learning companion. Explore the features below to get started.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  // Chapters with descriptions
                  ...List.generate(chapters.length, (index) {
                    final chapter = chapters[index];
                    
                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              chapter['icon'] as IconData,
                              color: Theme.of(context).colorScheme.onPrimaryContainer,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  chapter['title'] as String,
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  chapter['description'] as String,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                                    height: 1.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

