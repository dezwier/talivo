import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/constants/app_constants.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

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
    final currentUser = Provider.of<AuthProvider>(context, listen: false).currentUser;
    final intervalStartHours = currentUser?.leitnerIntervalStart ?? 23;

    final drawerWidth = MediaQuery.of(context).size.width;

    return Drawer(
      width: drawerWidth,
      backgroundColor: Colors.transparent,
      child: Column(
        children: [
          // Top section - uses theme primary color
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top,
              left: 16.0,
              right: 16.0,
              bottom: 12.0,
            ),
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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const AppLogo(
                      assetPath: 'assets/images/app_logo_transparant.png',
                      width: 45,
                      height: 45,
                    ),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'About Talivo',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: AppTypography.scaleFontSize(24),
                            color: topBarTextColor,
                          ),
                        ),
                        Text(
                          'Version ${AppConstants.appVersion}',
                          style: TextStyle(
                            fontSize: AppTypography.scaleFontSize(12),
                            color: topBarTextColor.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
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
          // Content section - collapsible parts
          Expanded(
            child: Container(
              color: surfaceColor,
              child: ListView(
                padding: const EdgeInsets.all(16.0),
                children: [
                  const SizedBox(height: 8),
                  Text(
                    'Welcome to Talivo',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your learning companion that applies the science behind language acquisition in a fun, effective and personal way.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Introduction',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildExpandableSection(
                    context,
                    title: 'Reason of existence',
                    icon: Icons.flag_outlined,
                    child: _buildMissionAndUseCasesContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    title: 'Science behind language acquisition',
                    icon: Icons.psychology_outlined,
                    child: _buildScienceContent(context),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Structure',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildExpandableSection(
                    context,
                    title: 'Create',
                    icon: Icons.edit_outlined,
                    child: Text(
                      'Create your own flashcards! Choose an image and caption. Choose the languages the flashcard should be created for, and an optional topic island it should be part of.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                        height: 1.6,
                      ),
                    ),
                  ),
                  _buildExpandableSection(
                    context,
                    title: 'Dictionary',
                    icon: Icons.menu_book_outlined,
                    child: Text(
                      'Created cards are added to your dictionary and can be used for learning. Here you can browse, consult, manage, filter or export your flashcards.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                        height: 1.6,
                      ),
                    ),
                  ),
                  _buildExpandableSection(
                    context,
                    title: 'Learn',
                    icon: Icons.school_outlined,
                    child: _buildLearnContent(context, intervalStartHours),
                  ),
                  _buildExpandableSection(
                    context,
                    title: 'Topic Islands',
                    icon: Icons.folder_special_outlined,
                    child: Text(
                      'Topic islands are collections of cards that let you talk comfortably about a particular subject in your target language. Create your own topics, follow public ones from the community, or share private topics with others. Topics you create, follow, or have shared with you appear in your dictionary and in your lessons by default.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                        height: 1.6,
                      ),
                    ),
                  ),
                  _buildExpandableSection(
                    context,
                    title: 'Profile',
                    icon: Icons.person_outline,
                    child: Text(
                      'Manage your account settings, view your learning statistics, and customize your experience. Track your progress, set preferences, and access your personal learning dashboard.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                        height: 1.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntroBullet(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    final theme = Theme.of(context);
    final bulletColor = theme.colorScheme.primary;
    final textColor = theme.colorScheme.onSurface.withValues(alpha: 0.8);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, right: 12),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: bulletColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: textColor,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissionAndUseCasesContent(BuildContext context) {
    final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
      height: 1.6,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'We want to help people learn a language in a fun and effective way. Here is how we do it.',
          style: bodyStyle,
        ),
        const SizedBox(height: 16),
        _buildIntroBullet(
          context,
          title: 'Effective learning method',
          body:
              'As explained in the next part on the science behind language acquisition, our exercises are designed to help you retain words and phrases, with a focus on pronunciation and personal connnection. The human brain is capable of retaining a great deal - we want to put that potential to real use.',
        ),
        _buildIntroBullet(
          context,
          title: 'Fun factor',
          body:
              'Using your own images and phrases makes learning a lot more engaging. Many people have hundreds of photos on their phones that rarely see the light of day. Talivo puts them to good use. Think of it as your own deck of personal memory cards; a photo album helping you build relevant vocabulary.',
        ),
      ],
    );
  }

  Widget _buildScienceContent(BuildContext context) {
    final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
      height: 1.6,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Talivo is built on 4 principles that research shows make language learning more effective.',
          style: bodyStyle,
        ),
        const SizedBox(height: 16),
        _buildIntroBullet(
          context,
          title: 'Pronunciation first',
          body:
              'Understanding the sound system of your target language is critical to sound like a native. That\'s why every card comes with audio recording and IPA pronunciation symbols. We also strongly recommend using your keyboard microphone to record your input in the free-cloze exercises.',
        ),
        _buildIntroBullet(
          context,
          title: 'Personal Connection',
          body:
              'Create your own flashcards! As you use your own photos and captions, you build stronger connections and retain longer. Where other apps often show words only, we think it is vital to enrich them with images, sound and memory. Also using phrases rather than words introduces real-life context and fires more connections.',
        ),
        _buildIntroBullet(
          context,
          title: 'Topic Islands',
          body:
              'Build small islands of vocabulary and phrases around topics that matter to you - introducing yourself, work interactions, travel interactions, famous quotes, or any scenario you want to master. Each topic island keeps related language in one place so you can practice in context.',
        ),
        _buildIntroBullet(
          context,
          title: 'Spaced Repetition',
          body:
              'Reviews are scheduled using the Leitner system so you see cards when you\'re about to forget them. This strengthens long-term retention without wasting time on material you already know. Complete exercises to move cards up bins and graduate them.',
        ),
      ],
    );
  }

  Widget _buildExpandableSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          visualDensity: VisualDensity(vertical: -1),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          leading: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              color: Theme.of(context).colorScheme.onPrimaryContainer,
              size: 16,
            ),
          ),
          title: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: AppTypography.scaleFontSize(14),
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: child,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLearnContent(BuildContext context, int intervalStartHours) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          "Learn your cards using a spaced repetition system. Completing exercises correctly moves cards up to higher bins. The goal is to 'graduate' your cards by moving them all the way to the last bin!",
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 20),
        // Leitner subsection
        Text(
          'What is the Leitner System?',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'The Leitner System is a spaced repetition learning method. Cards are organized into bins based on how well you know them. When you answer correctly, cards move to higher bins with longer review times. When you answer incorrectly, cards move to lower bins for more frequent review.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'How It Works',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '• Newly learned cards start in bin 1\n'
          '• Correct cards move to the next bin\n'
          '• Incorrect cards move down 2 bins (or bin 1)\n'
          '• Reaching bin 10 graduates the card\n'
          '• Cards in higher bins are reviewed less often',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Review Intervals (bins 1–10)',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        ...List.generate(10, (index) {
          final binNumber = index + 1;
          final intervalHours = _calculateFibonacciInterval(binNumber, intervalStartHours);
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Bin $binNumber',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  'After ' + _formatInterval(intervalHours),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            height: 1.6,
          ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  static int _calculateFibonacciInterval(int binNumber, int intervalStartHours) {
    if (binNumber <= 0) return intervalStartHours;
    if (binNumber == 1) return intervalStartHours;
    if (binNumber == 2) return intervalStartHours;
    int fibPrev = intervalStartHours;
    int fibCurr = intervalStartHours;
    for (int i = 3; i <= binNumber; i++) {
      final fibNext = fibPrev + fibCurr;
      fibPrev = fibCurr;
      fibCurr = fibNext;
    }
    return fibCurr;
  }

  static String _formatInterval(int hours) {
    final parts = <String>[];
    final totalMonths = hours ~/ 720;
    final remainingAfterMonths = hours % 720;
    final totalWeeks = remainingAfterMonths ~/ 168;
    final remainingAfterWeeks = remainingAfterMonths % 168;
    final totalDays = remainingAfterWeeks ~/ 24;
    final remainingHours = remainingAfterWeeks % 24;
    if (totalMonths > 0) {
      parts.add('$totalMonths ${totalMonths == 1 ? 'month' : 'months'}');
      if (parts.length < 2 && totalWeeks > 0) {
        parts.add('$totalWeeks ${totalWeeks == 1 ? 'week' : 'weeks'}');
      } else if (parts.length < 2 && totalDays > 0) {
        parts.add('$totalDays ${totalDays == 1 ? 'day' : 'days'}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
      }
    } else if (totalWeeks > 0) {
      parts.add('$totalWeeks ${totalWeeks == 1 ? 'week' : 'weeks'}');
      if (parts.length < 2 && totalDays > 0) {
        parts.add('$totalDays ${totalDays == 1 ? 'day' : 'days'}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
      }
    } else if (totalDays > 0) {
      parts.add('$totalDays ${totalDays == 1 ? 'day' : 'days'}');
      if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
      }
    } else {
      parts.add('$remainingHours ${remainingHours == 1 ? 'hour' : 'hours'}');
    }
    return parts.join(' ');
  }
}
