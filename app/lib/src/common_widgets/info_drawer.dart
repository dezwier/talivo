import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:archipelago/src/constants/app_version.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/common_widgets/app_logo.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

part 'info_drawer_sections.dart';

const String _kPrivacyPolicyAsset = 'assets/policies/privacy-policy.md';
const String _kTermsPolicyAsset = 'assets/policies/terms-and-conditions.md';
const String _kCommunityGuidelinesAsset =
    'assets/policies/community-guidelines.md';
const String _kDataDeletionPolicyAsset =
    'assets/policies/data-and-account-deletion.md';

/// Stable keys for shell-persisted accordion state (not localized titles).
abstract final class InfoDrawerSectionId {
  static const mission = 'mission';
  static const science = 'science';
  static const ipa = 'ipa';
  static const create = 'create';
  static const cards = 'cards';
  static const learn = 'learn';
  static const guide = 'guide';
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
                  color: Colors.black.withValues(alpha: 0.1),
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
                      assetPath: 'assets/images/app_logo_mark_transparant.png',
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
                          AppLocalizations.of(context)!
                              .aboutVersionLabel(appVersion),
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
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 40),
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
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.7),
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
                    title: AppLocalizations.of(context)!
                        .aboutScienceBehindLanguageAcquisition,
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
                      AppLocalizations.of(context)!
                          .aboutCreateDrawerDescription,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.8),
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
                    child: _buildLearnContent(context),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.guide,
                    title: AppLocalizations.of(context)!.navGuide,
                    icon: Icons.menu_book_outlined,
                    child: Text(
                      AppLocalizations.of(context)!.aboutGuideDrawerDescription,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.8),
                            height: 1.6,
                          ),
                    ),
                  ),
                  _buildExpandableSection(
                    context,
                    sectionId: InfoDrawerSectionId.profile,
                    title: AppLocalizations.of(context)!.navProfile,
                    icon: Icons.person_outline,
                    child: Text(
                      AppLocalizations.of(context)!
                          .aboutProfileDrawerDescription,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.8),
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
                    title: AppLocalizations.of(context)!
                        .aboutDataAndAccountDeletion,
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
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.3),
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
          visualDensity: const VisualDensity(vertical: -1),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          leading: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Theme.of(context)
                  .colorScheme
                  .primaryContainer
                  .withValues(alpha: 0.5),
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
}
