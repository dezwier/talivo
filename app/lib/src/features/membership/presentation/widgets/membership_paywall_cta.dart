import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_colors.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const String kPremiumPrivacyUrl = 'https://learnfromdata.ai/talivo/privacy';
const String kPremiumTermsUrl = 'https://learnfromdata.ai/talivo/terms';

/// Monthly / yearly plan chips with store-localized prices.
class PremiumPlanPicker extends StatelessWidget {
  const PremiumPlanPicker({
    super.key,
    required this.selectedProductId,
    required this.monthlyPrice,
    required this.yearlyPrice,
    required this.enabled,
    required this.onSelected,
    this.yearlyPerMonth,
    this.yearlySaving,
  });

  /// The yearly price per month, and what it saves on twelve months, in percent.
  final String? yearlyPerMonth;
  final int? yearlySaving;

  final String selectedProductId;
  final String? monthlyPrice;
  final String? yearlyPrice;
  final bool enabled;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IntrinsicHeight(
        child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _PlanCard(
            title: l10n.premiumPlanMonthly,
            price: monthlyPrice,
            selected: selectedProductId == kPremiumMonthlyProductId,
            enabled: enabled && monthlyPrice != null,
            onTap: () => onSelected(kPremiumMonthlyProductId),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _PlanCard(
            title: l10n.premiumPlanYearly,
            price: yearlyPrice,
            selected: selectedProductId == kPremiumYearlyProductId,
            enabled: enabled && yearlyPrice != null,
            note: yearlyPerMonth == null ? null : l10n.premiumPerMonth(yearlyPerMonth!),
            badge: yearlySaving == null ? null : l10n.premiumSavePercent(yearlySaving!),
            onTap: () => onSelected(kPremiumYearlyProductId),
          ),
        ),
      ],
    ));
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.note,
    this.badge,
  });

  final String? note;
  final String? badge;
  final String title;
  final String? price;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface.withValues(alpha: 0.7));
    return Semantics(
      selected: selected,
      button: true,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.passthrough,
        children: [
          Material(
            color: selected ? PremiumColors.goldTint(context) : scheme.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: enabled ? onTap : null,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 11, 12, 9),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected ? PremiumColors.goldDark : scheme.outline.withValues(alpha: 0.35),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: muted?.copyWith(fontWeight: FontWeight.w600)),
                    Text(
                      price ?? '—',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    if (note != null) Text(note!, style: muted),
                  ],
                ),
              ),
            ),
          ),
          if (badge != null)
            Positioned(
              top: -10,
              right: 10,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: PremiumColors.gold, borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    badge!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: PremiumColors.onGold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The plans, the button and what a trial costs after it: always in view on the Premium screen.
class PremiumPaywallCta extends StatelessWidget {
  const PremiumPaywallCta({
    super.key,
    required this.products,
    required this.productsLoading,
    required this.selectedProductId,
    required this.isBusy,
    required this.onSelectPlan,
    required this.onSubscribe,
    this.trialDays = const {},
  });

  /// The free trial of each product that has one, in days.
  final Map<String, int> trialDays;

  /// What a year saves on twelve months, in percent; null when it is not worth telling.
  static int? yearlySaving(ProductDetails? monthly, ProductDetails? yearly) {
    if (monthly == null || yearly == null || monthly.currencyCode != yearly.currencyCode) return null;
    if (monthly.rawPrice <= 0 || yearly.rawPrice <= 0) return null;
    final percent = ((1 - yearly.rawPrice / (12 * monthly.rawPrice)) * 100).floor();
    return percent >= 5 ? percent : null;
  }

  static String? _perMonth(ProductDetails? yearly) => yearly == null || yearly.rawPrice <= 0
      ? null
      : SubscriptionPurchaseService.formatStorePrice(ProductDetails(
          id: yearly.id,
          title: yearly.title,
          description: yearly.description,
          price: '', // formatted from the amount
          rawPrice: yearly.rawPrice / 12,
          currencyCode: yearly.currencyCode,
        ));

  final Map<String, ProductDetails> products;
  final bool productsLoading;
  final String selectedProductId;
  final bool isBusy;
  final ValueChanged<String> onSelectPlan;
  final VoidCallback onSubscribe;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final monthly = products[kPremiumMonthlyProductId];
    final yearly = products[kPremiumYearlyProductId];
    final selectedAvailable = products.containsKey(selectedProductId);
    final trial = selectedAvailable ? trialDays[selectedProductId] : null;
    final selectedPrice = SubscriptionPurchaseService.formatStorePrice(products[selectedProductId]);
    final canSubscribe = !isBusy && !productsLoading && selectedAvailable;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (productsLoading)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l10n.premiumProductsLoading,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else if (products.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              l10n.premiumProductsUnavailable,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          PremiumPlanPicker(
            selectedProductId: selectedProductId,
            monthlyPrice: SubscriptionPurchaseService.formatStorePrice(monthly),
            yearlyPrice: SubscriptionPurchaseService.formatStorePrice(yearly),
            yearlyPerMonth: _perMonth(yearly),
            yearlySaving: yearlySaving(monthly, yearly),
            enabled: !isBusy,
            onSelected: onSelectPlan,
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: canSubscribe ? onSubscribe : null,
          icon: isBusy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.workspace_premium, size: 20),
          label: Text(
            isBusy
                ? l10n.premiumPleaseWait
                : trial != null
                    ? l10n.premiumTrialCta(trial)
                    : l10n.premiumCta,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: AppTypography.scaleFontSize(16),
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: PremiumColors.gold,
            foregroundColor: PremiumColors.onGold,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        if (trial != null && selectedPrice != null) ...[
          const SizedBox(height: 8),
          Text(
            l10n.premiumTrialDisclosure(
              trial,
              selectedProductId == kPremiumYearlyProductId
                  ? l10n.premiumPerYear(selectedPrice)
                  : l10n.premiumPerMonth(selectedPrice),
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.35),
          ),
        ],
      ],
    );
  }
}

/// Restore, how the subscription renews, and the legal links: at the end of the Premium screen.
class PremiumPaywallLegal extends StatelessWidget {
  const PremiumPaywallLegal({super.key, required this.isBusy, required this.onRestore});

  final bool isBusy;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextButton(
          onPressed: isBusy ? null : onRestore,
          child: Text(l10n.premiumRestorePurchases),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.premiumAutoRenewDisclosure,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
            height: 1.4,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          children: [
            _LegalLink(label: l10n.premiumPrivacyPolicy, url: kPremiumPrivacyUrl),
            _LegalLink(label: l10n.premiumTermsOfUse, url: kPremiumTermsUrl),
          ],
        ),
      ],
    );
  }
}

class _LegalLink extends StatelessWidget {
  const _LegalLink({required this.label, required this.url});

  final String label;
  final String url;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () {
        launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      },
      child: Text(
        label,
        style: TextStyle(
          decoration: TextDecoration.underline,
          fontSize: AppTypography.scaleFontSize(13),
        ),
      ),
    );
  }
}
