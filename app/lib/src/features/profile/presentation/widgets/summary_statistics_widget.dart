import 'dart:async';
import 'package:flutter/material.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';

class SummaryStatisticsWidget extends StatelessWidget {
  final SummaryStats? summaryStats;
  final List<Language> languages;
  final Map<String, int> activityCounts;
  final List<String>? orderedLanguageCodes;
  final double horizontalMargin;

  const SummaryStatisticsWidget({
    super.key,
    this.summaryStats,
    required this.languages,
    required this.activityCounts,
    this.orderedLanguageCodes,
    this.horizontalMargin = 0,
  });

  /// Format number with compact notation (e.g., 1.2k for 1200+)
  String _formatCompactNumber(int value) {
    if (value >= 1000) {
      final thousands = value / 1000;
      if (thousands % 1 == 0) {
        return '${thousands.toInt()}k';
      } else {
        return '${thousands.toStringAsFixed(1)}k';
      }
    }
    return value.toString();
  }

  /// Format number with dot group separator (e.g., 1405 -> 1.405)
  String _formatNumberWithDotSeparator(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();

    for (int i = 0; i < digits.length; i++) {
      buffer.write(digits[i]);
      final remaining = digits.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) {
        buffer.write('.');
      }
    }

    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final statsByCode = <String, LanguageStat>{
      for (final stat in summaryStats?.languageStats ?? const <LanguageStat>[])
        stat.languageCode: stat,
    };

    final orderedLearningCodes = orderedLanguageCodes ??
        orderedProfileLanguageCodes(
          sortMetrics: sortMetricsFromLanguageStats(
            summaryStats?.languageStats ?? const <LanguageStat>[],
            activityCounts: activityCounts,
          ),
        );

    if (orderedLearningCodes.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalMargin),
      child: Column(
        children: [
          for (int i = 0; i < orderedLearningCodes.length; i++) ...[
            () {
              final code = orderedLearningCodes[i];
              String languageName = code.toUpperCase();
              for (final language in languages) {
                if (language.code == code) {
                  languageName = getLanguageDisplayName(context, language);
                  break;
                }
              }
              return _SummaryLanguageTile(
                languageCode: code,
                languageName: languageName,
                cardsMade: statsByCode[code]?.cardsMade ?? 0,
                lemmaCount: statsByCode[code]?.lemmaCount ?? 0,
                graduatedCount: statsByCode[code]?.graduatedCount ?? 0,
                uniqueWordsCount: statsByCode[code]?.uniqueWordsCount ?? 0,
                formatCompactNumber: _formatCompactNumber,
                formatNumberWithDotSeparator: _formatNumberWithDotSeparator,
              );
            }(),
            if (i < orderedLearningCodes.length - 1) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _SummaryLanguageTile extends StatefulWidget {
  final String languageCode;
  final String languageName;
  final int cardsMade;
  final int lemmaCount;
  final int graduatedCount;
  final int uniqueWordsCount;
  final String Function(int) formatCompactNumber;
  final String Function(int) formatNumberWithDotSeparator;

  const _SummaryLanguageTile({
    required this.languageCode,
    required this.languageName,
    required this.cardsMade,
    required this.lemmaCount,
    required this.graduatedCount,
    required this.uniqueWordsCount,
    required this.formatCompactNumber,
    required this.formatNumberWithDotSeparator,
  });

  @override
  State<_SummaryLanguageTile> createState() => _SummaryLanguageTileState();
}

class _SummaryLanguageTileState extends State<_SummaryLanguageTile> {
  bool _showLanguageTooltip = false;
  Timer? _tooltipTimer;

  @override
  void dispose() {
    _tooltipTimer?.cancel();
    super.dispose();
  }

  void _showTooltip() {
    _tooltipTimer?.cancel();
    setState(() => _showLanguageTooltip = true);
    _tooltipTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _showLanguageTooltip = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 60,
          child: Row(
            children: [
              SizedBox(
                width: 72,
                height: double.infinity,
                child: Semantics(
                  label: widget.languageName,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 2, 2, 2),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Align(
                          alignment: Alignment.center,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _showTooltip,
                            child: LanguageFlagWidget(
                              languageCode: widget.languageCode,
                              size: 50,
                            ),
                          ),
                        ),
                        if (_showLanguageTooltip)
                          Positioned(
                            left: -4,
                            right: -4,
                            top: 2,
                            child: IgnorePointer(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .inverseSurface,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  widget.languageName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onInverseSurface,
                                      ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildCounterItem(
                          context: context,
                          value: widget.formatCompactNumber(widget.cardsMade),
                          label: l10n.commonSummaryCreated,
                        ),
                      ),
                      Expanded(
                        child: _buildCounterItem(
                          context: context,
                          value: widget.formatCompactNumber(widget.lemmaCount),
                          label: l10n.commonSummaryLearning,
                        ),
                      ),
                      Expanded(
                        child: _buildCounterItem(
                          context: context,
                          value:
                              widget.formatCompactNumber(widget.graduatedCount),
                          label: l10n.commonSummaryGraduated,
                        ),
                      ),
                      Expanded(
                        child: _buildCounterItem(
                          context: context,
                          value: widget
                              .formatNumberWithDotSeparator(widget.uniqueWordsCount),
                          label: l10n.commonSummaryWords,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCounterItem({
    required BuildContext context,
    required String value,
    required String label,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final tight = constraints.maxHeight < 42 || constraints.maxWidth < 58;
        final valueFontSize = tight ? 15.0 : 16.0;
        final labelFontSize = tight ? 10.0 : 11.0;
        final valueLabelGap = tight ? 2.0 : 3.0;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                    height: 1.0,
                    fontSize: valueFontSize,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: valueLabelGap),
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.6),
                    fontSize: labelFontSize,
                    height: 1.0,
                  ),
              strutStyle: const StrutStyle(height: 1.0, forceStrutHeight: true),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ],
        );
      },
    );
  }
}
