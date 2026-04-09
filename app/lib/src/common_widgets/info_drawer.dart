import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:archipelago/src/constants/app_version.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const String _kPrivacyPolicyAsset = 'assets/policies/privacy-policy.md';
const String _kTermsPolicyAsset = 'assets/policies/terms-and-conditions.md';
const String _kCommunityGuidelinesAsset = 'assets/policies/community-guidelines.md';
const String _kDataDeletionPolicyAsset = 'assets/policies/data-and-account-deletion.md';

/// Stable keys for shell-persisted accordion state (not localized titles).
abstract final class InfoDrawerSectionId {
  static const mission = 'mission';
  static const science = 'science';
  static const ipa = 'ipa';
  static const create = 'create';
  static const cards = 'cards';
  static const learn = 'learn';
  static const profile = 'profile';
  static const privacy = 'privacy';
  static const terms = 'terms';
  static const communityGuidelines = 'communityGuidelines';
  static const dataDeletion = 'dataDeletion';
}

class InfoDrawer extends StatefulWidget {
  const InfoDrawer({
    super.key,
    required this.scrollController,
    required this.expandedSectionKeys,
    required this.onExpandedSectionKeysChanged,
  });

  /// Owned by a long-lived parent (e.g. app shell) so scroll position survives
  /// closing and reopening the drawer.
  final ScrollController scrollController;

  /// Which accordion sections are expanded; owned by the app shell.
  final Set<String> expandedSectionKeys;

  final ValueChanged<Set<String>> onExpandedSectionKeysChanged;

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
    final intervalStartHours = currentUser?.leitnerIntervalStart ?? 5;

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
              bottom: 6.0,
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
                      width: 40,
                      height: 40,
                    ),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppLocalizations.of(context)!.aboutTalivo,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: AppTypography.scaleFontSize(24),
                            color: topBarTextColor,
                          ),
                        ),
                        Text(
                          AppLocalizations.of(context)!.aboutVersionLabel(appVersion),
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
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  icon: const Icon(Icons.close, color: topBarTextColor),
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: AppLocalizations.of(context)!.aboutClose,
                ),
              ],
            ),
          ),
          // Content section - collapsible parts
          Expanded(
            child: Container(
              color: surfaceColor,
              child: ListView(
                controller: widget.scrollController,
                padding: const EdgeInsets.all(16.0),
                children: [
                  const SizedBox(height: 8),
                  Text(
                    AppLocalizations.of(context)!.aboutWelcomeToTalivo,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppLocalizations.of(context)!.aboutWelcomeSubtitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    AppLocalizations.of(context)!.aboutIntroduction,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.mission,
                    title: AppLocalizations.of(context)!.aboutReasonOfExistence,
                    icon: Icons.flag_outlined,
                    child: _buildMissionAndUseCasesContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.science,
                    title: AppLocalizations.of(context)!.aboutScienceBehindLanguageAcquisition,
                    icon: Icons.psychology_outlined,
                    child: _buildScienceContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.ipa,
                    title: AppLocalizations.of(context)!.aboutIpaTitle,
                    icon: Icons.record_voice_over_outlined,
                    child: _buildIpaContent(context),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context)!.aboutStructure,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.create,
                    title: AppLocalizations.of(context)!.navCreate,
                    icon: Icons.edit_outlined,
                    child: Text(
                      AppLocalizations.of(context)!.aboutCreateDrawerDescription,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                        height: 1.6,
                      ),
                    ),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.cards,
                    title: AppLocalizations.of(context)!.navCards,
                    icon: Icons.menu_book_outlined,
                    child: _buildDictionaryContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.learn,
                    title: AppLocalizations.of(context)!.navLearn,
                    icon: Icons.school_outlined,
                    child: _buildLearnContent(context, intervalStartHours),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.profile,
                    title: AppLocalizations.of(context)!.navProfile,
                    icon: Icons.person_outline,
                    child: Text(
                      AppLocalizations.of(context)!.aboutProfileDrawerDescription,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                        height: 1.6,
                      ),
                    ),
                  ),
                  if (kDebugMode) ...[
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        throw StateError('This is test exception');
                      },
                      child: const Text('Verify Sentry Setup'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context)!.aboutPolicies,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.privacy,
                    title: AppLocalizations.of(context)!.privacyPolicy,
                    icon: Icons.privacy_tip_outlined,
                    child: _buildPrivacyPolicyContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.terms,
                    title: 'Terms & Conditions',
                    icon: Icons.gavel_outlined,
                    child: _buildTermsAndConditionsContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.communityGuidelines,
                    title: 'Community Guidelines',
                    icon: Icons.rule_outlined,
                    child: _buildCommunityGuidelinesContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.dataDeletion,
                    title: AppLocalizations.of(context)!.aboutDataAndAccountDeletion,
                    icon: Icons.delete_outline,
                    child: _buildDataPolicyContent(context),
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
          AppLocalizations.of(context)!.aboutMissionIntro,
          style: bodyStyle,
        ),
        const SizedBox(height: 16),
        _buildIntroBullet(
          context,
          title: AppLocalizations.of(context)!.aboutEffectiveLearningMethod,
          body: AppLocalizations.of(context)!.aboutEffectiveLearningMethodBody,
        ),
        _buildIntroBullet(
          context,
          title: AppLocalizations.of(context)!.aboutFunFactor,
          body: AppLocalizations.of(context)!.aboutFunFactorBody,
        ),
      ],
    );
  }

  Widget _buildDictionaryContent(BuildContext context) {
    final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
      height: 1.6,
    );
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.aboutDictionaryDrawerIntro,
          style: bodyStyle,
        ),
        const SizedBox(height: 16),
        _buildIntroBullet(
          context,
          title: l10n.aboutDictionaryDrawerFilterButton,
          body: l10n.aboutDictionaryDrawerFilterButtonBody,
        ),
        _buildIntroBullet(
          context,
          title: l10n.aboutDictionaryDrawerExportButton,
          body: l10n.aboutDictionaryDrawerExportButtonBody,
        ),
        _buildIntroBullet(
          context,
          title: l10n.aboutDictionaryDrawerGenerateButton,
          body: l10n.aboutDictionaryDrawerGenerateButtonBody,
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
          AppLocalizations.of(context)!.aboutScienceIntro,
          style: bodyStyle,
        ),
        const SizedBox(height: 16),
        _buildIntroBullet(
          context,
          title: AppLocalizations.of(context)!.aboutPronunciationFirst,
          body: AppLocalizations.of(context)!.aboutPronunciationFirstBody,
        ),
        _buildIntroBullet(
          context,
          title: AppLocalizations.of(context)!.aboutPersonalConnection,
          body: AppLocalizations.of(context)!.aboutPersonalConnectionBody,
        ),
        _buildIntroBullet(
          context,
          title: AppLocalizations.of(context)!.aboutTopicIslandsScience,
          body: AppLocalizations.of(context)!.aboutTopicIslandsScienceBody,
        ),
        _buildIntroBullet(
          context,
          title: AppLocalizations.of(context)!.aboutSpacedRepetition,
          body: AppLocalizations.of(context)!.aboutSpacedRepetitionBody,
        ),
      ],
    );
  }

  static const String _kIpaChartAsset = 'assets/images/IPA_chart_2020.png';
  static const String _kIpaChartUrl =
      'https://www.internationalphoneticassociation.org/content/full-ipa-chart';

  Widget _buildIpaContent(BuildContext context) {
    final bodyStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
      height: 1.6,
    );
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.aboutIpaWhatIs, style: bodyStyle),
        const SizedBox(height: 12),
        Text(l10n.aboutIpaWhyEssential, style: bodyStyle),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: () => _showIpaChartZoom(context),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                _kIpaChartAsset,
                fit: BoxFit.contain,
                width: double.infinity,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => launchUrl(
              Uri.parse(_kIpaChartUrl),
              mode: LaunchMode.externalApplication,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.aboutIpaMoreInfo,
                  style: bodyStyle?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    decoration: TextDecoration.underline,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.open_in_new,
                  size: 16,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showIpaChartZoom(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          appBar: AppBar(
            title: Text(AppLocalizations.of(context)!.aboutIpaTitle),
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          body: InteractiveViewer(
            minScale: 0.5,
            maxScale: 4,
            child: Center(
              child: Image.asset(
                _kIpaChartAsset,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrivacyPolicyContent(BuildContext context) {
    return _buildMarkdownPolicyContent(context, _kPrivacyPolicyAsset);
  }

  Widget _buildDataPolicyContent(BuildContext context) {
    return _buildMarkdownPolicyContent(context, _kDataDeletionPolicyAsset);
  }

  Widget _buildTermsAndConditionsContent(BuildContext context) {
    return _buildMarkdownPolicyContent(context, _kTermsPolicyAsset);
  }

  Widget _buildCommunityGuidelinesContent(BuildContext context) {
    return _buildMarkdownPolicyContent(context, _kCommunityGuidelinesAsset);
  }

  Future<String> _loadPolicyMarkdown(String assetPath) {
    return rootBundle.loadString(assetPath);
  }

  Widget _buildMarkdownPolicyContent(BuildContext context, String assetPath) {
    final theme = Theme.of(context);
    return FutureBuilder<String>(
      future: _loadPolicyMarkdown(assetPath),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        if (snapshot.hasError || !snapshot.hasData || snapshot.data!.trim().isEmpty) {
          return Text(
            'Policy content is currently unavailable.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
            ),
          );
        }
        return MarkdownBody(
          data: snapshot.data!,
          selectable: true,
          styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
            p: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.85),
              height: 1.55,
            ),
            h1: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            h2: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            h3: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      },
    );
  }

  Widget _buildExpandableSection(
    BuildContext context, {
    required String sectionId,
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    final expanded = widget.expandedSectionKeys.contains(sectionId);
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
          key: ValueKey<String>('info_accordion_${sectionId}_$expanded'),
          initiallyExpanded: expanded,
          onExpansionChanged: (open) {
            final next = Set<String>.from(widget.expandedSectionKeys);
            if (open) {
              next.add(sectionId);
            } else {
              next.remove(sectionId);
            }
            widget.onExpandedSectionKeysChanged(next);
          },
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
          AppLocalizations.of(context)!.aboutLearnIntro,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 20),
        // Leitner subsection
        Text(
          AppLocalizations.of(context)!.aboutWhatIsLeitner,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          AppLocalizations.of(context)!.aboutLeitnerDescription,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          AppLocalizations.of(context)!.aboutHowItWorks,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          AppLocalizations.of(context)!.aboutHowItWorksBullets,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
            height: 1.6,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          AppLocalizations.of(context)!.aboutReviewIntervalsBins,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        ...List.generate(15, (index) {
          final binNumber = index + 1;
          final intervalHours = _calculateFibonacciInterval(binNumber, intervalStartHours);
          final l10n = AppLocalizations.of(context)!;
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.aboutBinLabel(binNumber.toString()),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  l10n.aboutAfterInterval(_formatInterval(context, intervalHours)),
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

  static String _formatInterval(BuildContext context, int hours) {
    final l10n = AppLocalizations.of(context)!;
    final parts = <String>[];
    final totalMonths = hours ~/ 720;
    final remainingAfterMonths = hours % 720;
    final totalWeeks = remainingAfterMonths ~/ 168;
    final remainingAfterWeeks = remainingAfterMonths % 168;
    final totalDays = remainingAfterWeeks ~/ 24;
    final remainingHours = remainingAfterWeeks % 24;
    if (totalMonths > 0) {
      parts.add('$totalMonths ${totalMonths == 1 ? l10n.aboutTimeUnitMonth : l10n.aboutTimeUnitMonths}');
      if (parts.length < 2 && totalWeeks > 0) {
        parts.add('$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}');
      } else if (parts.length < 2 && totalDays > 0) {
        parts.add('$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
      }
    } else if (totalWeeks > 0) {
      parts.add('$totalWeeks ${totalWeeks == 1 ? l10n.aboutTimeUnitWeek : l10n.aboutTimeUnitWeeks}');
      if (parts.length < 2 && totalDays > 0) {
        parts.add('$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
      } else if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
      }
    } else if (totalDays > 0) {
      parts.add('$totalDays ${totalDays == 1 ? l10n.aboutTimeUnitDay : l10n.aboutTimeUnitDays}');
      if (parts.length < 2 && remainingHours > 0) {
        parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
      }
    } else {
      parts.add('$remainingHours ${remainingHours == 1 ? l10n.aboutTimeUnitHour : l10n.aboutTimeUnitHours}');
    }
    return parts.join(' ');
  }
}
