import 'dart:async';

import 'package:flutter/material.dart';

import 'package:archipelago/src/features/membership/data/premium_products.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Premium on a free learner's own profile: what it opens, the free trial when the store gives
/// them one, and a tap to the whole comparison.
class PremiumProfileCard extends StatefulWidget {
  const PremiumProfileCard({super.key});

  static const cardKey = 'premium-profile-card';

  @override
  State<PremiumProfileCard> createState() => _PremiumProfileCardState();
}

class _PremiumProfileCardState extends State<PremiumProfileCard> {
  int? _trialDays;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTrial());
  }

  Future<void> _loadTrial() async {
    try {
      await SubscriptionPurchaseService.getProductDetails();
    } catch (_) {
      return; // no store: the card without a trial
    }
    if (!mounted) return;
    setState(() => _trialDays = SubscriptionPurchaseService.freeTrialDays(kPremiumYearlyProductId));
  }

  Future<void> _open() async {
    await showPremiumComparisonDrawer(context, source: 'profile');
    if (mounted) await _loadTrial();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final trial = _trialDays;
    return Material(
      key: const ValueKey<String>(PremiumProfileCard.cardKey),
      color: Color.alphaBlend(scheme.primary.withValues(alpha: 0.10), scheme.surface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
          child: Row(
            children: [
              Icon(Icons.workspace_premium, size: 28, color: scheme.primary),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Talivo Premium',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(l10n.premiumCardBody, style: theme.textTheme.bodySmall),
                    if (trial != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        l10n.premiumTrialCta(trial),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurface.withValues(alpha: 0.5)),
            ],
          ),
        ),
      ),
    );
  }
}
