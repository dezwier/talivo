import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/features/dictionary/domain/flashcard_export.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/flashcard_exports_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/flashcard_exports_sheet.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';
import 'package:flutter/material.dart';
import 'package:lfd_ui/lfd_ui.dart';

/// Cards matching the dictionary's filters, at most [FlashcardExportList.defaultMaxCards],
/// and how many match in all.
typedef ExportConceptIds = ({List<int> ids, int total});

/// Bottom drawer to export the filtered cards as a printable PDF.
///
/// The printed card has the native language on its front and the learning one on its
/// back (the request still calls them back and front). The PDF
/// is made on the server: Export queues it, the drawer closes and the exports sheet shows
/// its progress; a push says when it is ready (also when the app was closed).
class ExportFlashcardsDrawer extends StatefulWidget {
  const ExportFlashcardsDrawer({
    super.key,
    required this.fetchConceptIds,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    required this.allLanguages,
    this.scrollController,
    this.isSubscriber = true,
    this.onOpenPremiumDrawer,
    this.learningScriptCodes,
    this.topicId,
  });

  final Future<ExportConceptIds> Function() fetchConceptIds;

  /// Back of the cards.
  final String? nativeLanguageCode;

  /// Front of the cards.
  final String? learningLanguageCode;

  /// For full localized language names.
  final List<Language> allLanguages;
  final ScrollController? scrollController;

  /// Free users: one export a week, single A7 cards only, no title card.
  final bool isSubscriber;
  final VoidCallback? onOpenPremiumDrawer;

  /// Restricts which script lines appear on the learning-language (front) side; null = all.
  final List<String>? learningScriptCodes;

  /// The topic the cards come from (a topic deck, or one topic filtered): it heads the title card.
  final int? topicId;

  @override
  State<ExportFlashcardsDrawer> createState() => _ExportFlashcardsDrawerState();
}

class _ExportFlashcardsDrawerState extends State<ExportFlashcardsDrawer> {
  static const int _minCardsForTitleCard = 6;

  bool _arrangeForA4 = false;
  late bool _addTitleCard = widget.isSubscriber;
  bool _landscape = true;
  bool _submitting = false;

  List<int>? _ids;
  int _total = 0;
  String? _countError;

  bool _quotaLoading = true;
  int? _remainingThisWeek;
  int? _weeklyLimit;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCards();
      if (!widget.isSubscriber) _loadQuota();
    });
  }

  Future<void> _loadCards() async {
    try {
      final result = await widget.fetchConceptIds();
      if (!mounted) return;
      setState(() {
        _ids = result.ids;
        _total = result.total;
      });
    } catch (e) {
      if (mounted) setState(() => _countError = e.toString());
    }
  }

  Future<void> _loadQuota() async {
    final result = await FlashcardExportService.getExportQuota();
    final platformLimits = await PlatformLimitsService.getLimits();
    if (!mounted) return;
    setState(() {
      _quotaLoading = false;
      if (result['success'] == true) {
        final data = result['data'] as Map<String, dynamic>?;
        _remainingThisWeek = data?['remaining_this_week'] as int?;
        _weeklyLimit = data?['limit'] as int? ?? platformLimits?.free.weeklyExportLimit;
      }
    });
  }

  bool get _hasLanguages =>
      (widget.nativeLanguageCode ?? '').isNotEmpty && (widget.learningLanguageCode ?? '').isNotEmpty;

  bool get _loadingCards => _ids == null && _countError == null;

  int get _cardCount => _ids?.length ?? 0;

  bool get _canAddTitleCard => _cardCount >= _minCardsForTitleCard;

  bool get _outOfFreeExports =>
      !widget.isSubscriber && !_quotaLoading && (_remainingThisWeek ?? 1) <= 0;

  bool get _canExport =>
      _hasLanguages && !_loadingCards && _cardCount > 0 && !_submitting && !_outOfFreeExports;

  void _premiumOnly(VoidCallback ifSubscriber) {
    if (widget.isSubscriber) {
      ifSubscriber();
    } else {
      widget.onOpenPremiumDrawer?.call();
    }
  }

  Future<void> _export() async {
    final ids = _ids;
    if (!_canExport || ids == null) return;
    final navigator = Navigator.of(context);
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    setState(() => _submitting = true);
    try {
      await FlashcardExportsController.instance.start(
        conceptIds: ids,
        languageFront: widget.learningLanguageCode!,
        languageBack: widget.nativeLanguageCode!,
        arrangeForA4: widget.isSubscriber && _arrangeForA4,
        includeTitleCard: widget.isSubscriber && _canAddTitleCard && _addTitleCard,
        landscape: _landscape,
        learningScriptCodes: widget.learningScriptCodes,
        topicId: widget.topicId,
      );
      if (!mounted) return;
      navigator.pop();
      if (!rootContext.mounted) return;
      showFlashcardExportsSheet(rootContext);
    } on FlashcardExportFailure catch (e) {
      if (mounted) AppSnackbar.showError(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          const SheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.dictionaryExportFlashcardsTitle,
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: widget.scrollController,
              padding: EdgeInsets.zero,
              children: [
                _Banner(color: scheme.surface),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.of(context).padding.bottom + 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_hasLanguages) _summary(context) else _noLanguages(context),
                      const SizedBox(height: 24),
                      _sectionTitle(context, l10n.exportLayoutTitle),
                      const SizedBox(height: 8),
                      _OptionTile(
                        icon: _landscape ? Icons.crop_landscape : Icons.crop_portrait,
                        title: '${l10n.exportLayoutSingle} · A7',
                        description: l10n.exportLayoutSingleDescription,
                        selected: !_arrangeForA4 || !widget.isSubscriber,
                        onTap: () => setState(() => _arrangeForA4 = false),
                      ),
                      const SizedBox(height: 8),
                      _OptionTile(
                        icon: Icons.grid_view,
                        title: l10n.exportLayoutA4,
                        description: l10n.dictionaryExportArrangeForA4Description,
                        selected: _arrangeForA4 && widget.isSubscriber,
                        locked: !widget.isSubscriber,
                        onTap: () => _premiumOnly(() => setState(() => _arrangeForA4 = true)),
                      ),
                      const SizedBox(height: 16),
                      _SwitchRow(
                        title: l10n.exportLandscape,
                        description: l10n.exportLandscapeDescription,
                        value: _landscape,
                        onChanged: (v) => setState(() => _landscape = v),
                      ),
                      const SizedBox(height: 8),
                      _titleCardRow(context),
                      const SizedBox(height: 24),
                      _exportButton(context),
                      if (!widget.isSubscriber) _freeTier(context),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => showFlashcardExportsSheet(context),
                          icon: const Icon(Icons.history, size: 18),
                          label: Text(l10n.exportPastExports),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) => Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
      );

  Widget _noLanguages(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Text(
      l10n.dictionarySetNativeAndLearningLanguageToExport,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.error),
    );
  }

  Widget _summary(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final capped = _ids != null && _total > _cardCount;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _LanguageSide(
                  label: l10n.exportFront,
                  code: widget.nativeLanguageCode!,
                  allLanguages: widget.allLanguages,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.sync_alt, size: 18, color: scheme.onSurfaceVariant),
              ),
              Expanded(
                child: _LanguageSide(
                  label: l10n.exportBack,
                  code: widget.learningLanguageCode!,
                  allLanguages: widget.allLanguages,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          Row(
            children: [
              Icon(Icons.style_outlined, size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              if (_loadingCards)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              else if (_countError != null)
                Expanded(
                  child: Text(
                    _countError!,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                  ),
                )
              else
                Text(
                  l10n.exportCardCount(_cardCount),
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
            ],
          ),
          if (capped) ...[
            const SizedBox(height: 8),
            Text(
              l10n.exportTooManyCards(_total, _cardCount),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }

  Widget _titleCardRow(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = widget.isSubscriber && _canAddTitleCard;
    final description = !_loadingCards && !_canAddTitleCard
        ? '${l10n.dictionaryExportAddTitleCardDescription} ${l10n.dictionaryExportAddTitleCardNeedSix}.'
        : l10n.dictionaryExportAddTitleCardDescription;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: widget.isSubscriber
          ? (enabled ? () => setState(() => _addTitleCard = !_addTitleCard) : null)
          : widget.onOpenPremiumDrawer,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        l10n.dictionaryExportAddTitleCard,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      if (!widget.isSubscriber) ...[
                        const SizedBox(width: 6),
                        Icon(Icons.lock_outline, size: 16, color: scheme.onSurfaceVariant),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch(
              value: enabled && _addTitleCard,
              onChanged: enabled ? (v) => setState(() => _addTitleCard = v) : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _exportButton(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final label = _loadingCards || _cardCount == 0
        ? l10n.dictionaryExportButton
        : l10n.exportButtonCount(_cardCount);
    return FilledButton.icon(
      onPressed: _canExport ? _export : null,
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: _submitting
          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.picture_as_pdf_outlined),
      label: Text(
        label,
        style: TextStyle(fontSize: AppTypography.scaleFontSize(16), fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _freeTier(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_quotaLoading && _remainingThisWeek != null) ...[
          const SizedBox(height: 8),
          Text(
            l10n.exportFreeLeft(_remainingThisWeek!),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: _outOfFreeExports ? scheme.error : scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          l10n.dictionaryExportWeeklyLimitReached(_weeklyLimit ?? 1),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.8),
            height: 1.35,
          ),
        ),
        if (widget.onOpenPremiumDrawer != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: widget.onOpenPremiumDrawer,
            icon: const Icon(Icons.workspace_premium, size: 20),
            label: Text(l10n.premiumCta),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/images/export_flashcards_banner.png', fit: BoxFit.cover),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, color],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageSide extends StatelessWidget {
  const _LanguageSide({required this.label, required this.code, required this.allLanguages});

  final String label;
  final String code;
  final List<Language> allLanguages;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final language = allLanguages.firstWhere(
      (l) => l.code.toLowerCase() == code.toLowerCase(),
      orElse: () => Language(
        code: code,
        name: code,
        hasGender: false,
        hasMultipleArticles: false,
        hasTts: false,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            LanguageFlagWidget(languageCode: code, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                getLanguageDisplayName(context, language),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600, height: 1.2),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// An on/off option: title and description, the switch at the end; tapping the row toggles it.
class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// One choice of a single-select group, as a bordered card.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
    this.locked = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer.withValues(alpha: 0.35) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: selected ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                locked
                    ? Icons.lock_outline
                    : (selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                size: 20,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the export drawer. Concept ids are fetched while it shows.
void showExportFlashcardsDrawer({
  required BuildContext context,
  required Future<ExportConceptIds> Function() fetchConceptIds,
  required String? nativeLanguageCode,
  required String? learningLanguageCode,
  required List<Language> allLanguages,
  bool isSubscriber = true,
  VoidCallback? onOpenPremiumDrawer,
  List<String>? learningScriptCodes,
  int? topicId,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => ExportFlashcardsDrawer(
        fetchConceptIds: fetchConceptIds,
        nativeLanguageCode: nativeLanguageCode,
        learningLanguageCode: learningLanguageCode,
        allLanguages: allLanguages,
        scrollController: scrollController,
        isSubscriber: isSubscriber,
        onOpenPremiumDrawer: onOpenPremiumDrawer,
        learningScriptCodes: learningScriptCodes,
        topicId: topicId,
      ),
    ),
  );
}
