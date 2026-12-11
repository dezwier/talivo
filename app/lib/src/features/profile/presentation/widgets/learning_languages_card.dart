import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// One row of [LearningLanguagesCard].
@immutable
class LearningLanguageEntry {
  const LearningLanguageEntry({
    required this.languageCode,
    required this.languageName,
    this.words,
    this.graduated,
    this.isCurrent = false,
  });

  final String languageCode;
  final String languageName;

  /// Distinct words in play (learning and graduated); null when unknown.
  final int? words;

  /// Distinct graduated words; null when unknown.
  final int? graduated;

  /// The language the user is learning now.
  final bool isCurrent;

  /// Rows for the card: [currentCode] first, then [orderedCodes] (already
  /// sorted by activity). Counts come from [stats]; when [stats] is null
  /// (not loaded) they stay unknown.
  static List<LearningLanguageEntry> build({
    required String currentCode,
    required List<String> orderedCodes,
    required List<LanguageStat>? stats,
    required String Function(String code) nameFor,
  }) {
    final byCode = <String, LanguageStat>{
      for (final stat in stats ?? const <LanguageStat>[])
        stat.languageCode.toLowerCase(): stat,
    };
    final current = currentCode.trim().toLowerCase();
    final codes = <String>[
      if (current.isNotEmpty) current,
      for (final code in orderedCodes)
        if (code.toLowerCase() != current) code.toLowerCase(),
    ];
    return [
      for (final code in codes)
        LearningLanguageEntry(
          languageCode: code,
          languageName: nameFor(code),
          words: stats == null
              ? null
              : byCode[code]?.uniqueLearningWordsCount ?? 0,
          graduated: stats == null ? null : byCode[code]?.uniqueWordsCount ?? 0,
          isCurrent: code == current,
        ),
    ];
  }
}

/// The languages a user is learning, each with its word counts.
///
/// The current learning language comes first and is highlighted. With
/// [onDeleteLanguageProgress] set (own profile), a long press on a row offers
/// to delete that language's learning progress.
class LearningLanguagesCard extends StatefulWidget {
  const LearningLanguagesCard({
    super.key,
    required this.entries,
    this.isLoading = false,
    this.horizontalMargin = 0,
    this.onDeleteLanguageProgress,
  });

  final List<LearningLanguageEntry> entries;
  final bool isLoading;
  final double horizontalMargin;
  final Future<bool> Function(String languageCode)? onDeleteLanguageProgress;

  /// Height of one language row; placeholders and the empty state use it too.
  static const double rowHeight = 50;

  /// Width of each count column, so numbers line up under their header.
  /// Narrower on small phones so the language name keeps its room.
  static double countColumnWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 360 ? 60 : 72;

  @override
  State<LearningLanguagesCard> createState() => _LearningLanguagesCardState();
}

class _LearningLanguagesCardState extends State<LearningLanguagesCard> {
  String? _armedCode;
  bool _isDeleting = false;

  void _arm(String code) {
    if (widget.onDeleteLanguageProgress == null || _isDeleting) return;
    HapticFeedback.mediumImpact();
    setState(() => _armedCode = code);
  }

  void _disarm() {
    if (_armedCode == null || _isDeleting) return;
    setState(() => _armedCode = null);
  }

  Future<void> _delete(LearningLanguageEntry entry) async {
    final deleteProgress = widget.onDeleteLanguageProgress;
    if (deleteProgress == null || _isDeleting) return;
    final l10n = AppLocalizations.of(context)!;
    final name = entry.languageName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.profileDeleteLanguageProgressTitle(name)),
        content: Text(l10n.profileDeleteLanguageProgressBody(name)),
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
    final success = await deleteProgress(entry.languageCode);
    if (!mounted) return;
    setState(() {
      _isDeleting = false;
      _armedCode = null;
    });
    if (success) {
      AppSnackbar.showSuccess(
        context,
        l10n.profileDeleteLanguageProgressSuccess(name),
      );
    } else {
      AppSnackbar.showError(context, l10n.profileDeleteLanguageProgressFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canDelete = widget.onDeleteLanguageProgress != null;
    final Widget body;
    if (widget.isLoading) {
      body = const Column(
        children: [_PlaceholderRow(), _PlaceholderRow()],
      );
    } else if (widget.entries.isEmpty) {
      body = const _EmptyRow();
    } else {
      final entries = widget.entries;
      body = Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            // Hairline between two plain rows; the highlighted row has its own
            // background, so it needs none.
            if (i > 0 && !entries[i].isCurrent && !entries[i - 1].isCurrent)
              Divider(
                height: 1,
                thickness: 1,
                indent: _LanguageRow.innerPadding,
                endIndent: _LanguageRow.innerPadding,
                color: scheme.outline.withValues(alpha: 0.12),
              ),
            _LanguageRow(
              entry: entries[i],
              armed: _armedCode == entries[i].languageCode,
              isDeleting: _isDeleting && _armedCode == entries[i].languageCode,
              onLongPress:
                  canDelete ? () => _arm(entries[i].languageCode) : null,
              onDismiss: _disarm,
              onDelete: () => _delete(entries[i]),
            ),
          ],
        ],
      );
    }
    return Container(
      margin: EdgeInsets.symmetric(horizontal: widget.horizontalMargin),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outline.withValues(alpha: 0.2),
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
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _HeaderRow(
              showColumns: widget.isLoading || widget.entries.isNotEmpty,
            ),
            const SizedBox(height: 6),
            body,
          ],
        ),
      ),
    );
  }
}

/// Card title with the count column headers aligned over the numbers.
class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.showColumns});

  final bool showColumns;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final columnStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
      letterSpacing: 0.2,
    );
    Widget column(String label) => SizedBox(
          width: LearningLanguagesCard.countColumnWidth(context),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(label, style: columnStyle, maxLines: 1),
          ),
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Text(
            l10n.profileLanguagesTitle,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (showColumns) ...[
          column(l10n.profileLanguagesWords),
          column(l10n.profileLanguagesGraduated),
          const SizedBox(width: _LanguageRow.innerPadding),
        ],
      ],
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.entry,
    required this.armed,
    required this.isDeleting,
    required this.onLongPress,
    required this.onDismiss,
    required this.onDelete,
  });

  final LearningLanguageEntry entry;
  final bool armed;
  final bool isDeleting;
  final VoidCallback? onLongPress;
  final VoidCallback onDismiss;
  final VoidCallback onDelete;

  static const double innerPadding = 10;
  static const double flagSize = 28;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final highlight = entry.isCurrent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: GestureDetector(
        key: ValueKey<String>('learning-language-${entry.languageCode}'),
        behavior: HitTestBehavior.opaque,
        onLongPress: onLongPress,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Stack(
            children: [
              Container(
                height: LearningLanguagesCard.rowHeight,
                padding: const EdgeInsets.symmetric(horizontal: innerPadding),
                decoration: BoxDecoration(
                  color: highlight
                      ? scheme.onSurface.withValues(alpha: 0.05)
                      : null,
                ),
                child: Row(
                  children: [
                    LanguageFlagWidget(
                      languageCode: entry.languageCode,
                      size: flagSize,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            entry.languageName,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight:
                                  highlight ? FontWeight.w700 : FontWeight.w500,
                              height: 1.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (highlight)
                            Text(
                              l10n.profileLanguagesCurrent,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurface.withValues(alpha: 0.6),
                                height: 1.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    _Count(value: entry.words, emphasized: highlight),
                    _Count(value: entry.graduated, emphasized: highlight),
                  ],
                ),
              ),
              if (onLongPress != null)
                _DeleteOverlay(
                  visible: armed,
                  isDeleting: isDeleting,
                  onDismiss: onDismiss,
                  onDelete: onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A right-aligned count in tabular figures; a dash while unknown.
class _Count extends StatelessWidget {
  const _Count({required this.value, required this.emphasized});

  final int? value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final v = value;
    final text =
        v == null ? '–' : NumberFormat.decimalPattern(locale).format(v);
    final muted = v == null || v == 0;
    return SizedBox(
      width: LearningLanguagesCard.countColumnWidth(context),
      child: Text(
        text,
        textAlign: TextAlign.end,
        maxLines: 1,
        style: theme.textTheme.bodyLarge?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
          fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
          color:
              theme.colorScheme.onSurface.withValues(alpha: muted ? 0.4 : 0.87),
        ),
      ),
    );
  }
}

class _PlaceholderRow extends StatelessWidget {
  const _PlaceholderRow();

  @override
  Widget build(BuildContext context) {
    Widget count() => SizedBox(
          width: LearningLanguagesCard.countColumnWidth(context),
          child: const Align(
            alignment: Alignment.centerRight,
            child: ProfileInPlacePlaceholder(width: 32, height: 14),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: SizedBox(
        height: LearningLanguagesCard.rowHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _LanguageRow.innerPadding,
          ),
          child: Row(
            children: [
              ProfileInPlacePlaceholder(
                width: _LanguageRow.flagSize,
                height: _LanguageRow.flagSize * 2 / 3,
                borderRadius: BorderRadius.circular(3),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ProfileInPlacePlaceholder(width: 96, height: 14),
                ),
              ),
              count(),
              count(),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyRow extends StatelessWidget {
  const _EmptyRow();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: SizedBox(
        height: LearningLanguagesCard.rowHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _LanguageRow.innerPadding,
          ),
          child: Row(
            children: [
              SizedBox(
                width: _LanguageRow.flagSize,
                child: Icon(
                  Icons.translate_rounded,
                  size: 22,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppLocalizations.of(context)!.profileLanguagesEmpty,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteOverlay extends StatelessWidget {
  const _DeleteOverlay({
    required this.visible,
    required this.isDeleting,
    required this.onDismiss,
    required this.onDelete,
  });

  final bool visible;
  final bool isDeleting;
  final VoidCallback onDismiss;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
              color: scheme.surface.withValues(alpha: 0.85),
              child: Center(
                child: Material(
                  color: scheme.errorContainer,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: isDeleting ? null : onDelete,
                    child: Semantics(
                      button: true,
                      label: l10n.commonDeleteButton,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: isDeleting
                            ? Padding(
                                padding: const EdgeInsets.all(11),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: scheme.onErrorContainer,
                                ),
                              )
                            : Icon(
                                Icons.delete_outline_rounded,
                                size: 22,
                                color: scheme.error,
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
