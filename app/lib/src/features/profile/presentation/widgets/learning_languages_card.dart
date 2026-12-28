import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/domain/statistics.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_in_place_placeholder.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// How many of a subject's things (symbols, words, phrases or rules) a user has in a language.
@immutable
class SubjectCount {
  const SubjectCount({required this.learning, required this.graduated});

  /// In play: learning and graduated.
  final int learning;
  final int graduated;

  int of({required bool graduated}) => graduated ? this.graduated : learning;
}

/// One row of [LearningLanguagesCard].
@immutable
class LearningLanguageEntry {
  const LearningLanguageEntry({
    required this.languageCode,
    required this.languageName,
    this.symbols,
    this.words,
    this.phrases,
    this.rules,
    this.isLoaded = true,
    this.isCurrent = false,
  });

  final String languageCode;
  final String languageName;

  /// The language's symbols; null when it has none to learn.
  final SubjectCount? symbols;

  /// Distinct words; null only while unknown.
  final SubjectCount? words;

  /// Sentence cards; null only while unknown.
  final SubjectCount? phrases;

  /// The language's rules; null when it has none to learn.
  final SubjectCount? rules;

  /// False while the counts are not read yet: the row shows dashes.
  final bool isLoaded;

  /// The language the user is learning now.
  final bool isCurrent;

  /// Whether any of its symbols, words, phrases or rules is graduated.
  bool get hasGraduated =>
      (symbols?.graduated ?? 0) +
          (words?.graduated ?? 0) +
          (phrases?.graduated ?? 0) +
          (rules?.graduated ?? 0) >
      0;

  /// Rows for the card: [currentCode] first, then [orderedCodes] (already
  /// sorted by activity), then any language learned in symbols, phrases or rules only.
  /// Counts come from [stats]; when [stats] is null (not loaded) they stay unknown.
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
    int besideWords(LanguageStat stat) =>
        stat.symbolsLearningCount + stat.phrasesLearningCount + stat.rulesLearningCount;
    final others = [
      for (final stat in byCode.values)
        if (!codes.contains(stat.languageCode.toLowerCase()) && besideWords(stat) > 0) stat,
    ]..sort((a, b) => besideWords(b).compareTo(besideWords(a)));
    codes.addAll(others.map((stat) => stat.languageCode.toLowerCase()));
    return [
      for (final code in codes)
        LearningLanguageEntry(
          languageCode: code,
          languageName: nameFor(code),
          isLoaded: stats != null,
          symbols: byCode[code]?.hasSymbols ?? false
              ? SubjectCount(
                  learning: byCode[code]!.symbolsLearningCount,
                  graduated: byCode[code]!.symbolsGraduatedCount)
              : null,
          words: stats == null
              ? null
              : SubjectCount(
                  learning: byCode[code]?.uniqueLearningWordsCount ?? 0,
                  graduated: byCode[code]?.uniqueWordsCount ?? 0),
          phrases: stats == null
              ? null
              : SubjectCount(
                  learning: byCode[code]?.phrasesLearningCount ?? 0,
                  graduated: byCode[code]?.phrasesGraduatedCount ?? 0),
          rules: byCode[code]?.hasRules ?? false
              ? SubjectCount(
                  learning: byCode[code]!.rulesLearningCount,
                  graduated: byCode[code]!.rulesGraduatedCount)
              : null,
          isCurrent: code == current,
        ),
    ];
  }
}

/// The languages a user is learning, each with its words and phrases, and its symbols and rules
/// if it has them:
/// the ones in play or, with the card's switch, the graduated ones.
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

  /// Width of each of the [columns] count columns, so numbers line up under their header.
  /// Narrower on small phones, and more so with all four, so the language name keeps its room.
  static double countColumnWidth(BuildContext context, {required int columns}) {
    final width = MediaQuery.sizeOf(context).width;
    if (width < 360) return columns > 3 ? 40 : 46;
    return columns > 3 && width < 400 ? 46 : 56;
  }

  /// Kept free at the start of each count column, so a number or name that fills its column
  /// does not touch its neighbour.
  static const countColumnGap = 4.0;

  static const learningKey = 'languages-show-learning';
  static const graduatedKey = 'languages-show-graduated';

  /// The count of [subject] ("symbols", "words", "phrases" or "rules") in a language's row.
  static String countKey(String languageCode, String subject) => 'language-$languageCode-$subject';

  @override
  State<LearningLanguagesCard> createState() => _LearningLanguagesCardState();
}

class _LearningLanguagesCardState extends State<LearningLanguagesCard> {
  String? _armedCode;
  bool _isDeleting = false;

  /// What the user switched to; null until they do.
  bool? _chosen;

  /// The counts shown: the graduated ones, or all in play. Graduated from the start when
  /// anything is graduated in any language.
  bool get _graduated => _chosen ?? widget.entries.any((entry) => entry.hasGraduated);

  /// The rows shown: among the graduated counts, a language with nothing graduated is left out.
  List<LearningLanguageEntry> get _entries =>
      _graduated ? [for (final entry in widget.entries) if (entry.hasGraduated) entry] : widget.entries;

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
    // A subject no listed language has gets no column.
    final entries = _entries;
    final showSymbols = entries.any((entry) => entry.symbols != null);
    final showRules = entries.any((entry) => entry.rules != null);
    // Words and Phrases are always there; Symbols and Rules when a listed language has them.
    final columns = 2 + (showSymbols ? 1 : 0) + (showRules ? 1 : 0);
    final columnWidth = LearningLanguagesCard.countColumnWidth(context, columns: columns);
    final Widget body;
    if (widget.isLoading) {
      body = Column(
        children: [_PlaceholderRow(columnWidth: columnWidth), _PlaceholderRow(columnWidth: columnWidth)],
      );
    } else if (entries.isEmpty) {
      body = const _EmptyRow();
    } else {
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
              graduated: _graduated,
              showSymbols: showSymbols,
              showRules: showRules,
              columnWidth: columnWidth,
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
              showSymbols: showSymbols,
              showRules: showRules,
              columnWidth: columnWidth,
              graduated: _graduated,
              onGraduatedChanged: (value) => setState(() => _chosen = value),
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
  const _HeaderRow({
    required this.showColumns,
    required this.showSymbols,
    required this.showRules,
    required this.columnWidth,
    required this.graduated,
    required this.onGraduatedChanged,
  });

  final bool showColumns;
  final bool showSymbols;
  final bool showRules;
  final double columnWidth;
  final bool graduated;
  final ValueChanged<bool> onGraduatedChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final columnStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
      letterSpacing: 0.2,
    );
    Widget column(String label) => Container(
          width: columnWidth,
          padding: const EdgeInsetsDirectional.only(start: LearningLanguagesCard.countColumnGap),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(label, style: columnStyle, maxLines: 1),
          ),
        );
    final title = Text(
      l10n.profileLanguagesTitle,
      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    if (!showColumns) return title;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: title),
            _CountsSwitch(graduated: graduated, onChanged: onGraduatedChanged),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (showSymbols) column(l10n.studyModeSymbols),
            column(l10n.studyModeVocabulary),
            column(l10n.studyModePhrases),
            if (showRules) column(l10n.studyModeTheory),
            const SizedBox(width: _LanguageRow.innerPadding),
          ],
        ),
      ],
    );
  }
}

/// The card's small switch between the counts in play and the graduated ones.
class _CountsSwitch extends StatelessWidget {
  const _CountsSwitch({required this.graduated, required this.onChanged});

  final bool graduated;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    Widget side(String key, String label, bool value) {
      final selected = graduated == value;
      return Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          key: ValueKey<String>(key),
          behavior: HitTestBehavior.opaque,
          onTap: selected ? null : () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? scheme.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              boxShadow: selected
                  ? [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 3, offset: const Offset(0, 1))]
                  : null,
            ),
            child: Text(
              label,
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: scheme.onSurface.withValues(alpha: selected ? 0.9 : 0.55),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          side(LearningLanguagesCard.learningKey, l10n.filterStatusLearning, false),
          side(LearningLanguagesCard.graduatedKey, l10n.filterStatusGraduated, true),
        ],
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.entry,
    required this.graduated,
    required this.showSymbols,
    required this.showRules,
    required this.columnWidth,
    required this.armed,
    required this.isDeleting,
    required this.onLongPress,
    required this.onDismiss,
    required this.onDelete,
  });

  final LearningLanguageEntry entry;
  final bool graduated;
  final bool showSymbols;
  final bool showRules;
  final double columnWidth;
  final bool armed;
  final bool isDeleting;
  final VoidCallback? onLongPress;
  final VoidCallback onDismiss;
  final VoidCallback onDelete;

  static const double innerPadding = 10;
  static const double flagSize = 28;

  /// A subject's count: a dash while the counts are unknown, nothing when the language has no
  /// such subject.
  Widget _count(String subject, SubjectCount? count, bool highlight) => _Count(
        key: ValueKey<String>(LearningLanguagesCard.countKey(entry.languageCode, subject)),
        width: columnWidth,
        value: count?.of(graduated: graduated),
        absent: entry.isLoaded && count == null,
        emphasized: highlight,
      );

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
                    if (showSymbols) _count('symbols', entry.symbols, highlight),
                    _count('words', entry.words, highlight),
                    _count('phrases', entry.phrases, highlight),
                    if (showRules) _count('rules', entry.rules, highlight),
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

/// A right-aligned count in tabular figures; a dash while unknown, nothing when the language
/// has no such subject.
class _Count extends StatelessWidget {
  const _Count({
    super.key,
    required this.width,
    required this.value,
    required this.emphasized,
    this.absent = false,
  });

  final double width;
  final int? value;
  final bool emphasized;
  final bool absent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final v = value;
    final text = absent
        ? ''
        : v == null
            ? '–'
            : NumberFormat.decimalPattern(locale).format(v);
    final muted = v == null || v == 0;
    // A number too long for its column shrinks to fit.
    return Container(
      width: width,
      padding: const EdgeInsetsDirectional.only(start: LearningLanguagesCard.countColumnGap),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerEnd,
        child: Text(
          text,
          maxLines: 1,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
            color:
                theme.colorScheme.onSurface.withValues(alpha: muted ? 0.4 : 0.87),
          ),
        ),
      ),
    );
  }
}

class _PlaceholderRow extends StatelessWidget {
  const _PlaceholderRow({required this.columnWidth});

  final double columnWidth;

  @override
  Widget build(BuildContext context) {
    Widget count() => SizedBox(
          width: columnWidth,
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
