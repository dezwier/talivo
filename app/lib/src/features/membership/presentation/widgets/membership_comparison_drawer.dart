import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/membership/data/subscription_purchase_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

// Check (V) and cross (X) colors for the comparison table
const Color _checkGreen = Color.fromARGB(255, 77, 125, 80); // dark green
const Color _crossRedPastel = Color.fromARGB(255, 230, 104, 104); // pastel red

/// Bottom drawer for membership comparison: handle, title, close, then content.
/// Shown from Profile when user taps "Join".
class MembershipComparisonDrawer extends StatelessWidget {
  final ScrollController? scrollController;

  const MembershipComparisonDrawer({super.key, this.scrollController});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.dark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Title + close
              Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                child: Row(
                  children: [
                    Text(
                      l10n.membershipTitle,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: const MembershipComparisonContent(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reusable content for the membership comparison: table with per-row info, CTA.
class MembershipComparisonContent extends StatefulWidget {
  const MembershipComparisonContent({super.key});

  @override
  State<MembershipComparisonContent> createState() => _MembershipComparisonContentState();
}

class _MembershipComparisonContentState extends State<MembershipComparisonContent> {
  int? _expandedInfoRowIndex;
  bool _isPurchasing = false;

  Future<void> _onBecomeMemberPressed() async {
    if (_isPurchasing) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.currentUser == null) return;

    setState(() => _isPurchasing = true);
    String? message;
    try {
      final token = await SubscriptionPurchaseService.purchase();
      final result = await auth.registerSubscriptionFromPurchase(
        store: 'google_play',
        purchaseToken: token,
        productId: 'premium',
      );
      if (result['success'] == true) {
        message = 'You are now a member!';
        if (mounted) Navigator.of(context).pop();
      } else {
        message = result['message'] as String? ?? 'Something went wrong';
      }
    } catch (e) {
      message = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => _isPurchasing = false);
      if (mounted && message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final contentColor = Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    return Container(
      color: contentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          _buildComparisonTable(context, l10n),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _isPurchasing ? null : _onBecomeMemberPressed,
              icon: _isPurchasing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.workspace_premium, size: 20),
              label: Text(
                _isPurchasing ? 'Please wait…' : '${l10n.membershipBecomeMember} – €6.99',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: AppTypography.scaleFontSize(16),
                ),
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSectionHeaderRow(BuildContext context, AppLocalizations l10n, String sectionTitle, {bool isFirstSection = false}) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final primary = theme.colorScheme.primary;
    return Padding(
      padding: EdgeInsets.only(top: isFirstSection ? 0 : 16),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  sectionTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: primary,
                    fontWeight: FontWeight.w600,
                    fontSize: AppTypography.scaleFontSize(16),
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
              child: Center(
                child: Text(
                  l10n.membershipFree,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: onSurface,
                    fontSize: AppTypography.scaleFontSize(14),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 8),
              child: Center(
                child: Text(
                  l10n.membershipMember,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: primary,
                    fontSize: AppTypography.scaleFontSize(14),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonTable(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;
    final tableBackground = Theme.of(context).brightness == Brightness.dark
        ? AppColors.darkBackground
        : AppColors.lightBackground;

    Widget cell(String text, {bool bold = false}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: onSurface.withValues(alpha: 0.9),
              fontWeight: bold ? FontWeight.w600 : null,
              fontSize: AppTypography.scaleFontSize(13),
            ),
          ),
        ),
      );
    }

    Widget memberCell(String text) => cell(text, bold: true);

    Widget checkCell(bool value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        child: Center(
          child: Icon(
            value ? Icons.check_circle : Icons.cancel,
            size: 20,
            color: value ? _checkGreen : _crossRedPastel,
          ),
        ),
      );
    }

    // Sections: (sectionTitle, list of (label, explanation, freeCell, memberCell))
    final sections = [
      (
        l10n.membershipSectionCards,
        [
          (l10n.membershipTranslateLanguages, l10n.membershipInfoTranslateLanguages, checkCell(true), checkCell(true)),
          (l10n.membershipCreationLimit, l10n.membershipInfoCreationLimit, cell(l10n.membershipCreationLimitFree), memberCell(l10n.membershipCreationLimitMember)),
          (l10n.membershipAiImageCaption, l10n.membershipInfoAiImageCaption, checkCell(false), checkCell(true)),
          (l10n.membershipTopicIslands, l10n.membershipInfoTopicIslands, cell(l10n.membershipTopicIslandsFree), memberCell(l10n.membershipTopicIslandsMember)),
        ],
      ),
      (
        l10n.membershipSectionPhysical,
        [
          (l10n.membershipExportPrint, l10n.membershipInfoExportPrint, cell(l10n.membershipExportPrintFree), memberCell(l10n.membershipExportPrintMember)),
          (l10n.membershipCustomizePrinting, l10n.membershipInfoCustomizePrinting, checkCell(false), checkCell(true)),
        ],
      ),
      (
        l10n.membershipSectionLessonsReviews,
        [
          (l10n.membershipLessons, l10n.membershipInfoLessons, checkCell(true), checkCell(true)),
          (l10n.membershipCustomizedLessons, l10n.membershipInfoCustomizedLessons, checkCell(false), checkCell(true)),
        ],
      ),
      (
        l10n.membershipSectionTracking,
        [
          (l10n.membershipRowStatistics, l10n.membershipInfoStatistics, cell(l10n.membershipStatistics), memberCell(l10n.membershipStatisticsMember)),
          (l10n.membershipTrophies, l10n.membershipInfoTrophies, checkCell(false), checkCell(true)),
        ],
      ),
    ];

    final rows = <Widget>[];

    var globalRowIndex = 0;
    for (var s = 0; s < sections.length; s++) {
      final (sectionTitle, sectionRows) = sections[s];
      rows.add(_buildSectionHeaderRow(context, l10n, sectionTitle, isFirstSection: s == 0));
      for (final (label, explanation, freeCell, memberCell) in sectionRows) {
        final i = globalRowIndex++;
        rows.add(_tableRowWithInfo(context, i, label, explanation, freeCell, memberCell));
        rows.add(
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            child: _expandedInfoRowIndex == i
                ? TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 200),
                    builder: (context, value, child) => Opacity(
                      opacity: value,
                      child: child,
                    ),
                    child: _buildInfoExpansion(context, explanation),
                  )
                : const SizedBox.shrink(),
          ),
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: tableBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: rows,
      ),
    );
  }

  Widget _tableRowWithInfo(BuildContext context, int rowIndex, String label, String explanation, Widget freeCell, Widget memberCell) {
    final theme = Theme.of(context);
    final isExpanded = _expandedInfoRowIndex == rowIndex;
    final labelStyle = theme.textTheme.bodyMedium?.copyWith(
      color: isExpanded ? theme.colorScheme.primary : theme.colorScheme.onSurface,
      fontSize: AppTypography.scaleFontSize(14),
      fontWeight: FontWeight.w300,
    );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 0, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.25),
          width: 1,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            setState(() {
              _expandedInfoRowIndex = _expandedInfoRowIndex == rowIndex ? null : rowIndex;
            });
          },
          borderRadius: BorderRadius.circular(5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 4),
                  child: Text(label, style: labelStyle),
                ),
              ),
              Expanded(child: freeCell),
              Expanded(child: memberCell),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoExpansion(BuildContext context, String explanation) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Text(
        explanation,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
          height: 1.6,
        ),
      ),
    );
  }

}

/// Shows the membership comparison as a bottom drawer (draggable sheet).
void showMembershipComparisonDrawer(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => MembershipComparisonDrawer(
        scrollController: scrollController,
      ),
    ),
  );
}
