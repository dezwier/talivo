import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:archipelago/src/utils/learning_language_ordering.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';

class SummaryStatisticsWidget extends StatelessWidget {
  final SummaryStats? summaryStats;
  final List<Language> languages;
  final Map<String, int> activityCounts;
  final List<String>? orderedLanguageCodes;
  final double horizontalMargin;
  final Future<bool> Function(String languageCode)? onDeleteLanguageProgress;
  final bool isLoading;
  final List<String> fallbackLanguageCodes;

  const SummaryStatisticsWidget({
    super.key,
    this.summaryStats,
    required this.languages,
    required this.activityCounts,
    this.orderedLanguageCodes,
    this.horizontalMargin = 0,
    this.onDeleteLanguageProgress,
    this.isLoading = false,
    this.fallbackLanguageCodes = const [],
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

    var orderedLearningCodes = orderedLanguageCodes ??
        orderedProfileLanguageCodes(
          sortMetrics: sortMetricsFromLanguageStats(
            summaryStats?.languageStats ?? const <LanguageStat>[],
            activityCounts: activityCounts,
          ),
        );

    if (orderedLearningCodes.isEmpty && isLoading) {
      orderedLearningCodes = fallbackLanguageCodes
          .map((code) => code.trim())
          .where((code) => code.isNotEmpty)
          .toList(growable: false);
      if (orderedLearningCodes.isEmpty) {
        orderedLearningCodes = const [''];
      }
    }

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
                key: ValueKey(code.isEmpty ? 'loading' : code),
                languageCode: code,
                languageName: languageName,
                cardsMade: statsByCode[code]?.cardsMade ?? 0,
                lemmaCount: statsByCode[code]?.lemmaCount ?? 0,
                graduatedCount: statsByCode[code]?.graduatedCount ?? 0,
                uniqueWordsCount: statsByCode[code]?.uniqueWordsCount ?? 0,
                formatCompactNumber: _formatCompactNumber,
                formatNumberWithDotSeparator: _formatNumberWithDotSeparator,
                onDeleteLanguageProgress:
                    isLoading ? null : onDeleteLanguageProgress,
                isLoading: isLoading,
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
  final Future<bool> Function(String languageCode)? onDeleteLanguageProgress;
  final bool isLoading;

  const _SummaryLanguageTile({
    super.key,
    required this.languageCode,
    required this.languageName,
    required this.cardsMade,
    required this.lemmaCount,
    required this.graduatedCount,
    required this.uniqueWordsCount,
    required this.formatCompactNumber,
    required this.formatNumberWithDotSeparator,
    this.onDeleteLanguageProgress,
    this.isLoading = false,
  });

  @override
  State<_SummaryLanguageTile> createState() => _SummaryLanguageTileState();
}

class _SummaryLanguageTileState extends State<_SummaryLanguageTile> {
  bool _showLanguageTooltip = false;
  bool _showDeleteAction = false;
  bool _isDeleting = false;
  Timer? _tooltipTimer;

  @override
  void dispose() {
    _tooltipTimer?.cancel();
    super.dispose();
  }

  void _showTooltip() {
    if (_showDeleteAction) return;
    _tooltipTimer?.cancel();
    setState(() => _showLanguageTooltip = true);
    _tooltipTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() => _showLanguageTooltip = false);
    });
  }

  void _onLongPress() {
    if (widget.onDeleteLanguageProgress == null || _isDeleting) return;
    HapticFeedback.mediumImpact();
    _tooltipTimer?.cancel();
    setState(() {
      _showLanguageTooltip = false;
      _showDeleteAction = true;
    });
  }

  void _hideDeleteAction() {
    if (!_showDeleteAction || _isDeleting) return;
    setState(() => _showDeleteAction = false);
  }

  Future<void> _onDeletePressed() async {
    final deleteProgress = widget.onDeleteLanguageProgress;
    if (deleteProgress == null || _isDeleting) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n.profileDeleteLanguageProgressTitle(widget.languageName),
        ),
        content: Text(
          l10n.profileDeleteLanguageProgressBody(widget.languageName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            child: Text(l10n.commonDeleteButton),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _isDeleting = true);
    final success = await deleteProgress(widget.languageCode);
    if (!mounted) return;
    setState(() {
      _isDeleting = false;
      _showDeleteAction = false;
    });
    if (success) {
      AppSnackbar.showSuccess(
        context,
        l10n.profileDeleteLanguageProgressSuccess(widget.languageName),
      );
    } else {
      AppSnackbar.showError(
        context,
        l10n.profileDeleteLanguageProgressFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GestureDetector(
      onLongPress:
          widget.onDeleteLanguageProgress == null ? null : _onLongPress,
      child: Container(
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
            child: Stack(
              children: [
                Row(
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
                                child: widget.languageCode.isEmpty
                                    ? const ProfileInPlacePlaceholder.circle(
                                        size: 50,
                                      )
                                    : GestureDetector(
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
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: _buildCounterItem(
                                context: context,
                                value: widget
                                    .formatCompactNumber(widget.cardsMade),
                                label: l10n.commonSummaryCreated,
                                isLoading: widget.isLoading,
                              ),
                            ),
                            Expanded(
                              child: _buildCounterItem(
                                context: context,
                                value: widget
                                    .formatCompactNumber(widget.lemmaCount),
                                label: l10n.commonSummaryLearning,
                                isLoading: widget.isLoading,
                              ),
                            ),
                            Expanded(
                              child: _buildCounterItem(
                                context: context,
                                value: widget
                                    .formatCompactNumber(widget.graduatedCount),
                                label: l10n.commonSummaryGraduated,
                                isLoading: widget.isLoading,
                              ),
                            ),
                            Expanded(
                              child: _buildCounterItem(
                                context: context,
                                value: widget.formatNumberWithDotSeparator(
                                    widget.uniqueWordsCount),
                                label: l10n.commonSummaryWords,
                                isLoading: widget.isLoading,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                _LanguageProgressDeleteOverlay(
                  visible: _showDeleteAction,
                  isDeleting: _isDeleting,
                  onDismiss: _hideDeleteAction,
                  onDelete: _onDeletePressed,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCounterItem({
    required BuildContext context,
    required String value,
    required String label,
    required bool isLoading,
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
            SizedBox(
              height: valueFontSize + 2,
              child: isLoading
                  ? Align(
                      alignment: Alignment.center,
                      child: ProfileInPlacePlaceholder(
                        width: 28,
                        height: valueFontSize - 2,
                      ),
                    )
                  : Text(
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

class _LanguageProgressDeleteOverlay extends StatelessWidget {
  final bool visible;
  final bool isDeleting;
  final VoidCallback onDismiss;
  final VoidCallback onDelete;

  const _LanguageProgressDeleteOverlay({
    required this.visible,
    required this.isDeleting,
    required this.onDismiss,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: isDeleting ? null : onDismiss,
            child: ColoredBox(
              color: colorScheme.surface.withValues(alpha: 0.78),
              child: Center(
                child: TweenAnimationBuilder<double>(
                  tween:
                      Tween(begin: visible ? 0.86 : 1, end: visible ? 1 : 0.86),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  builder: (context, scale, child) {
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: Material(
                    color: colorScheme.errorContainer,
                    shape: const CircleBorder(),
                    elevation: visible ? 6 : 0,
                    shadowColor: Colors.black.withValues(alpha: 0.28),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: isDeleting ? null : onDelete,
                      child: Semantics(
                        button: true,
                        label: l10n.commonDeleteButton,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: isDeleting
                              ? Padding(
                                  padding: const EdgeInsets.all(11),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: colorScheme.onErrorContainer,
                                  ),
                                )
                              : Icon(
                                  Icons.delete_outline_rounded,
                                  color: colorScheme.error,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
