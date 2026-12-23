import 'package:flutter/material.dart';

import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_colors.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Free next to Premium, row by row; a tap on a row explains it.
class PremiumComparisonTable extends StatefulWidget {
  const PremiumComparisonTable({super.key, required this.limits});

  /// Null until they are loaded: the usual limits show.
  final PlatformLimits? limits;

  @override
  State<PremiumComparisonTable> createState() => _PremiumComparisonTableState();
}

class _PremiumComparisonTableState extends State<PremiumComparisonTable> {
  int? _explained;

  /// (label, explanation, free, premium); free is null when it is not included.
  List<(String, String, String?, String)> _rows(AppLocalizations l10n) {
    final limits = widget.limits;
    final free = limits?.free;
    final member = limits?.subscriber;
    final freeImages = free?.aiImageCaptionLimit ?? 0;
    String? codes(List<String> codes) => codes.isEmpty ? null : codes.join(', ');
    return [
      (l10n.premiumVocabPacks, l10n.premiumInfoVocabPacks, codes(limits?.freeVocabPacks ?? const ['A1.1']), l10n.premiumVocabPacksMember),
      (l10n.premiumTheory, l10n.premiumInfoTheory, codes(limits?.freeTheoryLevels ?? const ['A1']), l10n.premiumVocabPacksMember),
      (
        l10n.premiumCreationLimit,
        l10n.premiumInfoCreationLimit,
        l10n.premiumCreationLimitFree(free?.dailyLimitConcepts ?? 5),
        l10n.premiumCreationLimitMember(member?.dailyLimitConcepts ?? 100),
      ),
      (
        l10n.premiumAiImageCaption,
        l10n.premiumInfoAiImageCaption,
        freeImages > 0 ? l10n.premiumAiImageCaptionFree(freeImages) : null,
        l10n.premiumAiImageCaptionMember(member?.aiImageCaptionLimit ?? 10),
      ),
      (
        l10n.premiumTopicIslands,
        l10n.premiumInfoTopicIslands,
        l10n.premiumTopicIslandsFree(free?.topicIslandsLimit ?? 5),
        l10n.premiumTopicIslandsMember,
      ),
      (
        l10n.premiumExportPrint,
        l10n.premiumInfoExportPrint,
        l10n.premiumExportPrintFree(free?.weeklyExportLimit ?? 1),
        l10n.premiumExportPrintMember,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final line = theme.colorScheme.outline.withValues(alpha: 0.18);
    final gold = PremiumColors.goldText(context);
    final base = theme.textTheme.bodyMedium?.copyWith(fontSize: AppTypography.scaleFontSize(13));
    final head = base?.copyWith(fontWeight: FontWeight.w700);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row(
              const SizedBox.shrink(),
              Text(l10n.premiumFree, textAlign: TextAlign.center, style: head),
              Text(l10n.premiumMember, textAlign: TextAlign.center, style: head?.copyWith(color: gold)),
            ),
            for (final (i, (label, explanation, free, premium)) in _rows(l10n).indexed) ...[
              Divider(height: 1, thickness: 1, color: line),
              InkWell(
                onTap: () => setState(() => _explained = _explained == i ? null : i),
                child: _row(
                  Text(label, style: base),
                  free == null
                      ? Icon(Icons.remove_rounded, size: 18, color: theme.colorScheme.onSurface.withValues(alpha: 0.45))
                      : Text(free, textAlign: TextAlign.center, style: base),
                  Text(premium, textAlign: TextAlign.center, style: base?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: _explained != i
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                        child: Text(
                          explanation,
                          style: base?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                            height: 1.5,
                          ),
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(Widget label, Widget free, Widget premium) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 20,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 4, 11),
                child: Align(alignment: Alignment.centerLeft, child: label),
              ),
            ),
            Expanded(
              flex: 11,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 11),
                child: Center(child: free),
              ),
            ),
            Expanded(
              flex: 12,
              child: Builder(
                builder: (context) => Ink(
                  color: PremiumColors.goldTint(context),
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 11),
                  child: Center(child: premium),
                ),
              ),
            ),
          ],
        ),
      );
}
