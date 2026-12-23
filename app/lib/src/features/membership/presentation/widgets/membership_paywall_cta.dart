import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/membership/data/premium_products.dart';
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
    this.trialDays = const {},
  });

  /// The yearly price per month, and what it saves on twelve months, in percent.
  final String? yearlyPerMonth;
  final int? yearlySaving;

  /// The free trial of each product that has one, in days.
  final Map<String, int> trialDays;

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
            trialDays: trialDays[kPremiumMonthlyProductId],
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
            trialDays: trialDays[kPremiumYearlyProductId],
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
    this.trialDays,
  });

  final String? note;
  final String? badge;
  final int? trialDays;

  final String title;
  final String? price;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.outline.withValues(alpha: 0.35);
    return Material(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.08)
          : theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: selected ? 2 : 1),
          ),
          child: Column(
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                price ?? '—',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: AppTypography.scaleFontSize(14),
                ),
              ),
              if (note != null)
                Text(
                  note!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              if (badge != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
              if (trialDays != null) ...[
                const SizedBox(height: 6),
                Text(
                  AppLocalizations.of(context)!.premiumTrialDays(trialDays!),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Subscribe / restore / legal block shown under the comparison table.
class PremiumPaywallCta extends StatelessWidget {
  const PremiumPaywallCta({
    super.key,
    required this.products,
    required this.productsLoading,
    required this.selectedProductId,
    required this.isBusy,
    required this.onSelectPlan,
    required this.onSubscribe,
    required this.onRestore,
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
  final VoidCallback onRestore;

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
            trialDays: trialDays,
            enabled: !isBusy,
            onSelected: onSelectPlan,
          ),
        const SizedBox(height: 16),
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
        if (trial != null && selectedPrice != null) ...[
          const SizedBox(height: 10),
          Text(
            l10n.premiumTrialDisclosure(
              trial,
              selectedProductId == kPremiumYearlyProductId
                  ? l10n.premiumPerYear(selectedPrice)
                  : l10n.premiumPerMonth(selectedPrice),
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
        ],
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
        const SizedBox(height: 24),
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
