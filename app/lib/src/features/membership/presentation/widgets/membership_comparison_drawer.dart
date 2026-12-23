import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:provider/provider.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/core/analytics/app_analytics.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_paywall_cta.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const Color _checkGreen = Color.fromARGB(255, 77, 125, 80); // dark green
const Color _crossRedPastel = Color.fromARGB(255, 230, 104, 104); // pastel red

/// Bottom drawer for premium comparison: handle, title, close, then content.
/// Shown from Profile when user taps "Join".
/// When [showCta] is false (e.g. user is already premium), the "Get Premium" button is hidden.
class PremiumComparisonDrawer extends StatelessWidget {
  final ScrollController? scrollController;
  final bool showCta;
  final String source;

  const PremiumComparisonDrawer({
    super.key,
    this.scrollController,
    this.showCta = true,
    this.source = 'other',
  });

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
              const SheetHandle(),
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
                  child: PremiumComparisonContent(showCta: showCta, source: source),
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

  /// Where Premium was opened from; goes with the purchase event.
  final String source;

  const PremiumComparisonContent({super.key, this.showCta = true, this.source = 'other'});

  @override
  State<PremiumComparisonContent> createState() => _PremiumComparisonContentState();
}

class _PremiumComparisonContentState extends State<PremiumComparisonContent> {
  PlatformLimits? _platformLimits;
  int? _expandedInfoRowIndex;
  bool _isPurchasing = false;
  bool _productsLoading = true;
  Map<String, ProductDetails> _products = {};
  String _selectedProductId = kPremiumYearlyProductId;
  /// Banner message shown at top of drawer (never snackbar).
  String? _bannerMessage;
  bool _bannerIsError = true;
  Timer? _stillProcessingTimer;

  @override
  void initState() {
    super.initState();
    _loadPlatformLimits();
    _loadProducts();
  }

  Future<void> _loadPlatformLimits() async {
    // Always fetch fresh limits so admin config changes show without restarting the app.
    final limits = await PlatformLimitsService.getLimits(forceRefresh: true);
    if (!mounted) return;
    setState(() => _platformLimits = limits);
  }

  Future<void> _loadProducts() async {
    final products = await SubscriptionPurchaseService.getProductDetails();
    if (!mounted) return;
    setState(() {
      _products = products;
      _productsLoading = false;
      if (!products.containsKey(_selectedProductId) && products.isNotEmpty) {
        _selectedProductId = products.containsKey(kPremiumYearlyProductId)
            ? kPremiumYearlyProductId
            : products.keys.first;
      }
    });
  }

  @override
  void dispose() {
    _stillProcessingTimer?.cancel();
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
    final l10n = AppLocalizations.of(context)!;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.currentUser == null) {
      _showBanner(l10n.premiumSignInToSubscribe, isError: false);
      return;
    }

    // Single flight: busy until the purchase settles, however long the store takes.
    setState(() {
      _isPurchasing = true;
      _bannerMessage = null;
    });
    _stillProcessingTimer = Timer(const Duration(seconds: 90), () {
      _showBanner(l10n.premiumPurchaseStillProcessing, isError: false);
    });
    try {
      if (!await SubscriptionPurchaseService.isAvailable()) {
        _showBanner(l10n.premiumStoreUnavailable, isError: false);
        return;
      }
      final trial = SubscriptionPurchaseService.freeTrialDays(_selectedProductId) != null;
      await SubscriptionPurchaseService.purchase(_selectedProductId);
      analytics.track('premium_purchased', {
        'source': widget.source,
        'plan': _selectedProductId == kPremiumYearlyProductId ? 'yearly' : 'monthly',
        'trial': trial,
      });
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!SubscriptionPurchaseService.isUserCanceled(e)) {
        final message = e.toString().replaceFirst('Exception: ', '').trim();
        _showBanner(message.isEmpty ? 'Something went wrong. Try again.' : message);
      }
    } finally {
      _stillProcessingTimer?.cancel();
      if (mounted) setState(() => _isPurchasing = false);
    }
  }

  Future<void> _onRestorePressed() async {
    if (_isPurchasing) return;
    final l10n = AppLocalizations.of(context)!;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.currentUser == null) {
      _showBanner(l10n.premiumSignInToSubscribe, isError: false);
      return;
    }
    setState(() {
      _isPurchasing = true;
      _bannerMessage = null;
    });
    try {
      final restored = await SubscriptionPurchaseService.restorePurchases();
      if (!mounted) return;
      if (restored || auth.currentUser?.isSubscriber == true) {
        _showBanner(l10n.premiumRestoreSuccess, isError: false);
      } else {
        _showBanner(l10n.premiumRestoreNoneFound, isError: false);
      }
    } catch (e) {
      final message = e.toString().replaceFirst('Exception: ', '').trim();
      _showBanner(message.isEmpty ? l10n.premiumStoreUnavailable : message);
    } finally {
      if (mounted) setState(() => _isPurchasing = false);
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
          _buildAlwaysFree(context, l10n),
          if (widget.showCta) ...[
            const SizedBox(height: 24),
            PremiumPaywallCta(
              products: _products,
              productsLoading: _productsLoading,
              selectedProductId: _selectedProductId,
              trialDays: {
                for (final id in _products.keys)
                  if (SubscriptionPurchaseService.freeTrialDays(id) case final days?) id: days,
              },
              isBusy: _isPurchasing,
              onSelectPlan: (id) => setState(() => _selectedProductId = id),
              onSubscribe: _onGetPremiumPressed,
              onRestore: _onRestorePressed,
            ),
          ],
        ],
      ),
    );
  }

  /// What no one pays for, under the table: it compares only what differs.
  Widget _buildAlwaysFree(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle, size: 20, color: _checkGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${l10n.premiumAlwaysFree}: ',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: l10n.premiumAlwaysFreeList),
                ],
              ),
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
            ),
          ),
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
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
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

    const notIncluded = Padding(
      padding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Center(child: Icon(Icons.cancel, size: 20, color: _crossRedPastel)),
    );

    Widget freeCodes(List<String> codes) => codes.isEmpty ? notIncluded : cell(codes.join(', '));

    final free = _platformLimits?.free;
    final subscriber = _platformLimits?.subscriber;
    final freeDailyConcepts = free?.dailyLimitConcepts ?? 5;
    final subDailyConcepts = subscriber?.dailyLimitConcepts ?? 100;
    final freeAiCaption = free?.aiImageCaptionLimit ?? 0;
    final subAiCaption = subscriber?.aiImageCaptionLimit ?? 10;
    final freeTopicIslands = free?.topicIslandsLimit ?? 5;
    final freeWeeklyExport = free?.weeklyExportLimit ?? 1;
    final freePacks = _platformLimits?.freeVocabPacks ?? const ['A1.1'];
    final freeTheory = _platformLimits?.freeTheoryLevels ?? const ['A1'];

    // Sections: (sectionTitle, list of (label, explanation, freeCell, premiumCell))
    final sections = [
      (
        l10n.premiumSectionLearn,
        [
          (l10n.premiumVocabPacks, l10n.premiumInfoVocabPacks, freeCodes(freePacks), premiumCell(l10n.premiumVocabPacksMember)),
          (l10n.premiumTheory, l10n.premiumInfoTheory, freeCodes(freeTheory), premiumCell(l10n.premiumVocabPacksMember)),
        ],
      ),
      (
        l10n.premiumSectionCards,
        [
          (l10n.premiumCreationLimit, l10n.premiumInfoCreationLimit, cell(l10n.premiumCreationLimitFree(freeDailyConcepts)), premiumCell(l10n.premiumCreationLimitMember(subDailyConcepts))),
          (l10n.premiumAiImageCaption, l10n.premiumInfoAiImageCaption, freeAiCaption > 0 ? cell(l10n.premiumAiImageCaptionFree(freeAiCaption)) : notIncluded, premiumCell(l10n.premiumAiImageCaptionMember(subAiCaption))),
          (l10n.premiumTopicIslands, l10n.premiumInfoTopicIslands, cell(l10n.premiumTopicIslandsFree(freeTopicIslands)), premiumCell(l10n.premiumTopicIslandsMember)),
          (l10n.premiumExportPrint, l10n.premiumInfoExportPrint, cell(l10n.premiumExportPrintFree(freeWeeklyExport)), premiumCell(l10n.premiumExportPrintMember)),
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
/// [source] says what brought the learner here (`locked_pack`, `theory_level`, ...). Done when it
/// closes, bought or not.
Future<void> showPremiumComparisonDrawer(
  BuildContext context, {
  bool showCta = true,
  required String source,
}) {
  if (showCta) analytics.track('premium_viewed', {'source': source});
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => PremiumComparisonDrawer(
        scrollController: scrollController,
        showCta: showCta,
        source: source,
      ),
    ),
  );
}
