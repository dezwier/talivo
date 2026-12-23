import 'dart:async';

import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:lfd_ui/lfd_ui.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/core/analytics/app_analytics.dart';
import 'package:archipelago/src/features/membership/data/pack_preview_service.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:archipelago/src/features/membership/domain/premium_focus.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_paywall_cta.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_comparison_table.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_hero.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_sections.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// The Premium screen, in a bottom drawer: what comes next for the learner, what Premium gives, how
/// the trial goes and the comparison with free; the plans and the button stay in view under it.
/// Without [showCta] (they have Premium) nothing is for sale.
class PremiumComparisonDrawer extends StatefulWidget {
  const PremiumComparisonDrawer({
    super.key,
    this.scrollController,
    this.showCta = true,
    this.source = 'other',
    this.focus,
  });

  final ScrollController? scrollController;
  final bool showCta;

  /// Where Premium was opened from; goes with the purchase event.
  final String source;
  final PremiumFocus? focus;

  @override
  State<PremiumComparisonDrawer> createState() => _PremiumComparisonDrawerState();
}

class _PremiumComparisonDrawerState extends State<PremiumComparisonDrawer> {
  /// Below this height, or with much larger text, the plans scroll with the rest.
  static const _minHeightForFooter = 560.0;

  PlatformLimits? _platformLimits;
  PackPreview? _preview;
  bool _previewLoading = true;
  bool _isPurchasing = false;
  bool _productsLoading = true;
  Map<String, ProductDetails> _products = {};
  String _selectedProductId = kPremiumYearlyProductId;

  /// Message over the plans (never a snackbar).
  String? _bannerMessage;
  bool _bannerIsError = true;
  Timer? _stillProcessingTimer;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPlatformLimits());
    unawaited(_loadPreview());
    if (widget.showCta) unawaited(_loadProducts());
  }

  Future<void> _loadPlatformLimits() async {
    // Always fetch fresh limits so admin config changes show without restarting the app.
    final limits = await PlatformLimitsService.getLimits(forceRefresh: true);
    if (!mounted) return;
    setState(() => _platformLimits = limits);
  }

  /// The cards at the top; a level of the Course shows itself.
  Future<void> _loadPreview() async {
    final user = Provider.of<AuthProvider?>(context, listen: false)?.currentUser;
    final learning = user?.langLearning ?? '';
    PackPreview? preview;
    if (user != null && learning.isNotEmpty && widget.focus?.level == null) {
      preview = await PackPreviewService.load(
        native: user.langNative,
        learning: learning,
        pack: widget.focus?.pack,
      );
    }
    if (!mounted) return;
    setState(() {
      _preview = preview;
      _previewLoading = false;
    });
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

  Map<String, int> get _trialDays => {
        for (final id in _products.keys)
          if (SubscriptionPurchaseService.freeTrialDays(id) case final days?) id: days,
      };

  String? _language(BuildContext context) {
    final code = Provider.of<AuthProvider?>(context)?.currentUser?.langLearning;
    final languages = Provider.of<LanguagesProvider?>(context)?.languages ?? const [];
    for (final language in languages) {
      if (language.code == code) return getLanguageDisplayName(context, language);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height =
            widget.scrollController != null ? constraints.maxHeight : MediaQuery.sizeOf(context).height * 0.9;
        final footer = widget.showCta &&
            height >= _minHeightForFooter &&
            MediaQuery.textScalerOf(context).scale(10) <= 13;
        return Container(
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: dark ? AppColors.darkBackground : AppColors.lightBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: SingleChildScrollView(
                        controller: widget.scrollController,
                        child: _content(context, plansInside: widget.showCta && !footer),
                      ),
                    ),
                    Positioned(top: 12, right: 12, child: _closeButton(context)),
                  ],
                ),
              ),
              if (footer) _footer(context),
            ],
          ),
        );
      },
    );
  }

  Widget _closeButton(BuildContext context) => IconButton(
        icon: const Icon(Icons.close_rounded, size: 20),
        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black38,
          foregroundColor: Colors.white,
          minimumSize: const Size.square(36),
          padding: EdgeInsets.zero,
        ),
        onPressed: () => Navigator.of(context).pop(),
      );

  Widget _content(BuildContext context, {required bool plansInside}) {
    final l10n = AppLocalizations.of(context)!;
    final trial = widget.showCta ? _trialDays[_selectedProductId] : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PremiumHero(
          loading: _previewLoading,
          preview: _preview,
          focus: widget.focus,
          language: _language(context),
          member: !widget.showCta,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PremiumLevelPath(freeLevels: _platformLimits?.freeTheoryLevels ?? const ['A1']),
              const SizedBox(height: 4),
              PremiumBenefits(theoryFirst: widget.focus?.level != null),
              if (trial != null && trial > 1) ...[
                PremiumSectionTitle(l10n.premiumTrialHow),
                PremiumTrialTimeline(days: trial),
              ],
              PremiumSectionTitle(l10n.premiumCompareTitle),
              PremiumComparisonTable(limits: _platformLimits),
              const PremiumAlwaysFree(),
              if (plansInside) ...[const SizedBox(height: 24), _plans(context)],
              if (widget.showCta) ...[
                const SizedBox(height: 12),
                PremiumPaywallLegal(isBusy: _isPurchasing, onRestore: _onRestorePressed),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 14, offset: Offset(0, -3))],
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 12),
          child: Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: _plans(context)),
        ),
      );

  Widget _plans(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_bannerMessage != null) ...[_buildBanner(context), const SizedBox(height: 12)],
          PremiumPaywallCta(
            products: _products,
            productsLoading: _productsLoading,
            selectedProductId: _selectedProductId,
            trialDays: _trialDays,
            isBusy: _isPurchasing,
            onSelectPlan: (id) => setState(() => _selectedProductId = id),
            onSubscribe: _onGetPremiumPressed,
          ),
        ],
      );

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
}

/// Opens the Premium screen as a draggable bottom drawer. Without [showCta] (for who has Premium)
/// nothing is for sale. [focus] is the pack or level they wanted: the top is about it.
/// [source] says what brought the learner here (`locked_pack`, `theory_level`, ...). Done when it
/// closes, bought or not.
Future<void> showPremiumComparisonDrawer(
  BuildContext context, {
  bool showCta = true,
  required String source,
  PremiumFocus? focus,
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
        focus: focus,
      ),
    ),
  );
}
