import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/membership/data/subscription_purchase_service.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

// Check (V) and cross (X) colors for the comparison table
const Color _checkGreen = Color.fromARGB(255, 77, 125, 80); // dark green
const Color _crossRedPastel = Color.fromARGB(255, 230, 104, 104); // pastel red

/// Set to true when App Store / Play Store subscriptions are ready to sell.
const bool _kPremiumSubscriptionEnabled = false;

/// Bottom drawer for premium comparison: handle, title, close, then content.
/// Shown from Profile when user taps "Join".
/// When [showCta] is false (e.g. user is already premium), the "Get Premium" button is hidden.
class PremiumComparisonDrawer extends StatelessWidget {
  final ScrollController? scrollController;
  final bool showCta;

  const PremiumComparisonDrawer({super.key, this.scrollController, this.showCta = true});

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
                      l10n.premiumTitle,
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
                  child: PremiumComparisonContent(showCta: showCta),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Reusable content for the premium comparison: table with per-row info, optional CTA.
class PremiumComparisonContent extends StatefulWidget {
  final bool showCta;

  const PremiumComparisonContent({super.key, this.showCta = true});

  @override
  State<PremiumComparisonContent> createState() => _PremiumComparisonContentState();
}

class _PremiumComparisonContentState extends State<PremiumComparisonContent> {
  PlatformLimits? _platformLimits;
  int? _expandedInfoRowIndex;
  bool _isPurchasing = false;
  /// Banner message shown at top of drawer (never snackbar).
  String? _bannerMessage;
  bool _bannerIsError = true;
  Timer? _purchaseTimeoutTimer;

  @override
  void initState() {
    super.initState();
    _loadPlatformLimits();
  }

  Future<void> _loadPlatformLimits() async {
    final limits = await PlatformLimitsService.getLimits();
    if (!mounted) return;
    setState(() => _platformLimits = limits);
  }

  @override
  void dispose() {
    _purchaseTimeoutTimer?.cancel();
    super.dispose();
  }

  void _showBanner(String text, {bool isError = true}) {
    if (!mounted) return;
    setState(() {
      _bannerMessage = text;
      _bannerIsError = isError;
    });
  }

  Future<void> _onGetPremiumPressed() async {
    if (_isPurchasing) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.currentUser == null) {
      _showBanner('Please sign in to subscribe.', isError: false);
      return;
    }

    final available = await SubscriptionPurchaseService.isAvailable();
    if (!available) {
      _showBanner(
        'Subscriptions are available when the app is installed from the App Store or Play Store.',
        isError: false,
      );
      return;
    }

    setState(() {
      _isPurchasing = true;
      _bannerMessage = null;
    });
    _purchaseTimeoutTimer?.cancel();
    _purchaseTimeoutTimer = Timer(const Duration(seconds: 90), () {
      if (!mounted) return;
      setState(() => _isPurchasing = false);
      _showBanner('Purchase timed out or cancelled. You can try again.', isError: false);
    });
    String? message;
    bool isSuccess = false;
    try {
      final token = await SubscriptionPurchaseService.purchase();
      final isApple = !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.macOS);
      final store = isApple ? 'app_store' : 'google_play';
      final result = await auth.registerSubscriptionFromPurchase(
        store: store,
        purchaseToken: token,
        productId: kPremiumSubscriptionProductId,
      );
      if (result['success'] == true) {
        message = 'You now have Premium!';
        isSuccess = true;
        if (mounted) Navigator.of(context).pop();
      } else {
        message = result['message'] as String? ?? 'Something went wrong';
      }
    } catch (e) {
      message = e.toString().replaceFirst('Exception: ', '').trim();
      if (message.isEmpty) message = 'Something went wrong. Try again.';
    } finally {
      _purchaseTimeoutTimer?.cancel();
      _purchaseTimeoutTimer = null;
      if (mounted) setState(() => _isPurchasing = false);
      if (mounted && message != null && !isSuccess) {
        _showBanner(message, isError: true);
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
          if (_bannerMessage != null) ...[
            _buildBanner(context),
            const SizedBox(height: 12),
          ],
          _buildComparisonTable(context, l10n),
          if (widget.showCta) ...[
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _kPremiumSubscriptionEnabled && !_isPurchasing
                    ? _onGetPremiumPressed
                    : null,
                icon: _isPurchasing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.workspace_premium, size: 20),
                label: Text(
                  _isPurchasing ? 'Please wait…' : l10n.premiumCta,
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
            if (!_kPremiumSubscriptionEnabled) ...[
              const SizedBox(height: 10),
              Text(
                l10n.premiumSubscribeComingSoon,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  Widget _buildBanner(BuildContext context) {
    final msg = _bannerMessage!;
    final theme = Theme.of(context);
    final isError = _bannerIsError;
    final backgroundColor = isError
        ? theme.colorScheme.errorContainer
        : theme.colorScheme.surfaceContainerHighest;
    final foregroundColor = isError
        ? theme.colorScheme.onErrorContainer
        : theme.colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.info_outline_rounded : Icons.workspace_premium_rounded,
            size: 20,
            color: foregroundColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              msg,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 20, color: foregroundColor),
            onPressed: () => setState(() => _bannerMessage = null),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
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
                  l10n.premiumFree,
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
                  l10n.premiumMember,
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

    Widget premiumCell(String text) => cell(text, bold: true);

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

    final free = _platformLimits?.free;
    final subscriber = _platformLimits?.subscriber;
    final freeDailyConcepts = free?.dailyLimitConcepts ?? 5;
    final subDailyConcepts = subscriber?.dailyLimitConcepts ?? 100;
    final freeAiCaption = free?.aiImageCaptionLimit ?? 0;
    final subAiCaption = subscriber?.aiImageCaptionLimit ?? 10;
    final freeTopicIslands = free?.topicIslandsLimit ?? 5;
    final freeGrammar = free?.grammarBreakdownLimit ?? 5;
    final subGrammar = subscriber?.grammarBreakdownLimit ?? 100;
    final freeWeeklyExport = free?.weeklyExportLimit ?? 1;

    // Sections: (sectionTitle, list of (label, explanation, freeCell, premiumCell))
    final sections = [
      (
        l10n.premiumSectionCards,
        [
          (l10n.premiumTranslateLanguages, l10n.premiumInfoTranslateLanguages, checkCell(true), checkCell(true)),
          (l10n.premiumCreationLimit, l10n.premiumInfoCreationLimit, cell(l10n.premiumCreationLimitFree(freeDailyConcepts)), premiumCell(l10n.premiumCreationLimitMember(subDailyConcepts))),
          (l10n.premiumAiImageCaption, l10n.premiumInfoAiImageCaption, cell(l10n.premiumAiImageCaptionFree(freeAiCaption)), premiumCell(l10n.premiumAiImageCaptionMember(subAiCaption))),
          (l10n.premiumTopicIslands, l10n.premiumInfoTopicIslands, cell(l10n.premiumTopicIslandsFree(freeTopicIslands)), premiumCell(l10n.premiumTopicIslandsMember)),
          (l10n.premiumGrammaticalBreakdowns, l10n.premiumInfoGrammaticalBreakdowns, cell(l10n.premiumGrammaticalBreakdownsFree(freeGrammar)), premiumCell(l10n.premiumGrammaticalBreakdownsMember(subGrammar))),
        ],
      ),
      (
        l10n.premiumSectionPhysical,
        [
          (l10n.premiumExportPrint, l10n.premiumInfoExportPrint, cell(l10n.premiumExportPrintFree(freeWeeklyExport)), premiumCell(l10n.premiumExportPrintMember)),
          (l10n.premiumCustomizePrinting, l10n.premiumInfoCustomizePrinting, checkCell(false), checkCell(true)),
        ],
      ),
      (
        l10n.premiumSectionLessonsReviews,
        [
          (l10n.premiumLessons, l10n.premiumInfoLessons, checkCell(true), checkCell(true)),
          (l10n.premiumCustomizedLessons, l10n.premiumInfoCustomizedLessons, checkCell(true), checkCell(true)),
        ],
      ),
      (
        l10n.premiumSectionTracking,
        [
          (l10n.premiumRowStatistics, l10n.premiumInfoStatistics, cell(l10n.premiumStatistics), premiumCell(l10n.premiumStatisticsMember)),
          (l10n.premiumTrophies, l10n.premiumInfoTrophies, checkCell(false), checkCell(true)),
        ],
      ),
    ];

    final rows = <Widget>[];

    var globalRowIndex = 0;
    for (var s = 0; s < sections.length; s++) {
      final (sectionTitle, sectionRows) = sections[s];
      rows.add(_buildSectionHeaderRow(context, l10n, sectionTitle, isFirstSection: s == 0));
      for (final (label, explanation, freeCell, premiumCell) in sectionRows) {
        final i = globalRowIndex++;
        rows.add(_tableRowWithInfo(context, i, label, explanation, freeCell, premiumCell));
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

  Widget _tableRowWithInfo(BuildContext context, int rowIndex, String label, String explanation, Widget freeCell, Widget premiumCell) {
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
              Expanded(child: premiumCell),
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

/// Shows the premium comparison as a bottom drawer (draggable sheet).
/// When [showCta] is false, the "Get Premium" button is hidden (e.g. for premium users viewing info).
void showPremiumComparisonDrawer(BuildContext context, {bool showCta = true}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => PremiumComparisonDrawer(
        scrollController: scrollController,
        showCta: showCta,
      ),
    ),
  );
}
