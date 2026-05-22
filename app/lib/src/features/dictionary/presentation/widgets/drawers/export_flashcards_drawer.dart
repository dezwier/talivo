import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Bottom drawer for confirming export of completed concepts as flashcards (A7).
/// Front/back match dictionary cards: learning language on front, native on back.
/// Concept IDs are fetched only when the user presses Export.
class ExportFlashcardsDrawer extends StatefulWidget {
  /// Called when user presses Export; returns concept IDs matching current filters.
  final Future<List<int>> Function() fetchConceptIds;
  /// User's native language code (back of cards).
  final String? nativeLanguageCode;
  /// User's learning language code (front of cards).
  final String? learningLanguageCode;

  /// Resolved from the API; used for full localized language names in the drawer.
  final List<Language> allLanguages;

  final ScrollController? scrollController;

  /// When false and [onOpenPremiumDrawer] is set, a "Get Premium" button is shown below Export.
  final bool isSubscriber;
  /// Called when user taps "Get Premium"; typically closes this drawer and opens premium drawer.
  final VoidCallback? onOpenPremiumDrawer;

  /// Restricts which script lines appear on the learning-language (front) side; null = all.
  final List<String>? learningScriptCodes;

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
  });

  @override
  State<ExportFlashcardsDrawer> createState() => _ExportFlashcardsDrawerState();
}

class _ExportFlashcardsDrawerState extends State<ExportFlashcardsDrawer> {
  bool _isExporting = false;
  late final VoidCallback _exportProgressListener;
  late bool _arrangeForA4;
  late bool _addTitleCard;
  List<int>? _conceptIds;
  bool _loadingCount = true;

  bool _exportQuotaLoading = true;
  int? _exportRemainingThisWeek;
  int? _exportWeeklyLimit;

  static const int _minCardsForTitleCard = 6;

  @override
  void initState() {
    super.initState();
    _isExporting = FlashcardExportService.exportInProgress.value;
    _exportProgressListener = () {
      if (!mounted) return;
      final inProgress = FlashcardExportService.exportInProgress.value;
      if (_isExporting != inProgress) {
        setState(() => _isExporting = inProgress);
      }
    };
    FlashcardExportService.exportInProgress.addListener(_exportProgressListener);
    _arrangeForA4 = widget.isSubscriber;
    _addTitleCard = widget.isSubscriber;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConceptCount();
      if (!widget.isSubscriber) _loadExportQuota();
    });
  }

  @override
  void dispose() {
    FlashcardExportService.exportInProgress.removeListener(_exportProgressListener);
    super.dispose();
  }

  Future<void> _loadConceptCount() async {
    final ids = await widget.fetchConceptIds();
    if (!mounted) return;
    setState(() {
      _conceptIds = ids;
      _loadingCount = false;
    });
  }

  Future<void> _loadExportQuota() async {
    final result = await FlashcardExportService.getExportQuota();
    final platformLimits = await PlatformLimitsService.getLimits();
    if (!mounted) return;
    setState(() {
      _exportQuotaLoading = false;
      if (result['success'] == true) {
        final data = result['data'] as Map<String, dynamic>?;
        _exportRemainingThisWeek = data?['remaining_this_week'] as int?;
        _exportWeeklyLimit = data?['limit'] as int? ??
            platformLimits?.free.weeklyExportLimit;
      }
    });
  }

  int _exportLimitForMessage() => _exportWeeklyLimit ?? 1;

  bool get _canAddTitleCard =>
      !_loadingCount && _conceptIds != null && _conceptIds!.length >= _minCardsForTitleCard;

  bool get _canExport =>
      widget.nativeLanguageCode != null &&
      widget.nativeLanguageCode!.isNotEmpty &&
      widget.learningLanguageCode != null &&
      widget.learningLanguageCode!.isNotEmpty;

  bool get _exportButtonEnabled {
    if (widget.isSubscriber) return true;
    if (_exportQuotaLoading) return true;
    return _exportRemainingThisWeek != null && _exportRemainingThisWeek! > 0;
  }

  VoidCallback? get _exportButtonOnPressed {
    if (_canExport && !_isExporting && !_loadingCount && _exportButtonEnabled) {
      return _onExportPressed;
    }
    if (!widget.isSubscriber && widget.onOpenPremiumDrawer != null) {
      return () => widget.onOpenPremiumDrawer?.call();
    }
    return null;
  }

  bool get _exportButtonLooksDisabled =>
      !widget.isSubscriber && !_exportButtonEnabled;

  Language _languageFromCode(String code) {
    for (final l in widget.allLanguages) {
      if (l.code.toLowerCase() == code.toLowerCase()) {
        return l;
      }
    }
    return Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
      hasTts: false,
    );
  }

  Widget _languageSide({
    required BuildContext context,
    required String label,
    required String? code,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    if (code == null || code.isEmpty) {
      return Text(
        '—',
        style: theme.textTheme.titleSmall?.copyWith(
          color: colorScheme.onSurfaceVariant,
        ),
      );
    }
    final name = getLanguageDisplayName(context, _languageFromCode(code));
    return Align(
      alignment: Alignment.topLeft,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LanguageFlagWidget(languageCode: code, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _onExportPressed() async {
    final l10n = AppLocalizations.of(context);
    final native = widget.nativeLanguageCode;
    final learning = widget.learningLanguageCode;
    if (native == null || native.isEmpty || learning == null || learning.isEmpty) {
      AppSnackbar.showWarning(
        context,
        l10n?.dictionarySetNativeAndLearningLanguageToExport ?? 'Set native and learning language to export',
      );
      return;
    }
    if (_isExporting) return;
    final conceptIds = _conceptIds;
    if (conceptIds == null || conceptIds.isEmpty) {
      AppSnackbar.showWarning(
        context,
        l10n?.dictionaryNoConceptsToExport ?? 'No concepts to export',
      );
      return;
    }

    FlashcardExportService.setExportInProgress(true);

    try {
      final result = await FlashcardExportService.exportFlashcardsPdf(
        conceptIds: conceptIds,
        languagesFront: [learning],
        languagesBack: [native],
        arrangeForA4: _arrangeForA4,
        includeTitleCard: _canAddTitleCard && _addTitleCard,
        learningScriptCodes: widget.learningScriptCodes,
      );

      if (!mounted) return;

      // Capture localizations once; may be null if context is no longer valid (e.g. sheet dismissed).
      final l10nAfter = AppLocalizations.of(context);
      final success = result['success'] == true;
      if (success) {
        AppSnackbar.showSuccess(
          context,
          l10nAfter?.dictionaryFlashcardsExportedSuccessfully ?? 'Flashcards exported successfully',
        );
        Navigator.of(context).pop();
      } else {
        AppSnackbar.showError(
          context,
          result['message'] as String? ?? l10nAfter?.dictionaryFailedToExportFlashcards ?? 'Failed to export flashcards',
        );
      }
    } catch (e) {
      if (!mounted) return;
      final l10nCatch = AppLocalizations.of(context);
      AppSnackbar.showError(
        context,
        l10nCatch?.dictionaryExportError(e.toString()) ?? 'Export error: $e',
      );
    } finally {
      FlashcardExportService.setExportInProgress(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canExport = widget.nativeLanguageCode != null &&
        widget.nativeLanguageCode!.isNotEmpty &&
        widget.learningLanguageCode != null &&
        widget.learningLanguageCode!.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = widget.scrollController != null
            ? constraints.maxHeight
            : MediaQuery.of(context).size.height * 0.9;
        return Container(
          height: height,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Title
              Padding(
                padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
                child: Row(
                  children: [
                    Text(
                      l10n?.dictionaryExportFlashcardsTitle ?? 'Export flashcards',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              // Content
              Flexible(
                child: SingleChildScrollView(
                  controller: widget.scrollController,
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 196,
                        width: double.infinity,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.asset(
                              'assets/images/export_flashcards_banner.png',
                              fit: BoxFit.cover,
                              alignment: Alignment.center,
                            ),
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              height: 64,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Theme.of(context).colorScheme.surface.withValues(alpha: 0.85),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n?.dictionaryExportWhatWillBeExported ?? 'What will be exported',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: 14),
                            if (canExport)
                              Builder(
                                builder: (context) {
                                  final colorScheme = Theme.of(context).colorScheme;
                                  return Container(
                                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                                    decoration: BoxDecoration(
                                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                                      ),
                                    ),
                                    child: Table(
                                      columnWidths: const {
                                        0: FlexColumnWidth(),
                                        1: FixedColumnWidth(21),
                                        2: FlexColumnWidth(),
                                      },
                                      defaultVerticalAlignment: TableCellVerticalAlignment.top,
                                      children: [
                                        TableRow(
                                          children: [
                                            _languageSide(
                                              context: context,
                                              label: l10n?.dictionaryExportFrontLabel ?? 'Front',
                                              code: widget.learningLanguageCode,
                                            ),
                                            TableCell(
                                              verticalAlignment: TableCellVerticalAlignment.fill,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                                child: SizedBox(
                                                  width: 1,
                                                  child: ColoredBox(
                                                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            _languageSide(
                                              context: context,
                                              label: l10n?.dictionaryExportBackLabel ?? 'Back',
                                              code: widget.nativeLanguageCode,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              )
                            else
                              Text(
                                l10n?.dictionarySetNativeAndLearningLanguageToExport ??
                                    'Set native and learning language to export',
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: Theme.of(context).colorScheme.error,
                                    ),
                              ),
                            const SizedBox(height: 14),
                            Text(
                              l10n?.dictionaryExportDescription ??
                                  'Concepts matching your current filters will be exported as A7 cards.',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    height: 1.4,
                                  ),
                            ),
                            const SizedBox(height: 16),
                      // Add title card toggle
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: (!widget.isSubscriber && widget.onOpenPremiumDrawer != null)
                            ? () => widget.onOpenPremiumDrawer?.call()
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n?.dictionaryExportAddTitleCard ?? 'Add title card',
                                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      l10n?.dictionaryExportAddTitleCardDescription ?? 'Include a first card with topic title.',
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                    if (!_canAddTitleCard && !_loadingCount) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        l10n?.dictionaryExportAddTitleCardNeedSix ?? 'Need at least 6 cards.',
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Switch(
                                value: _addTitleCard,
                                onChanged: widget.isSubscriber && _canAddTitleCard
                                    ? (value) => setState(() => _addTitleCard = value == true)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                      // A4 print layout toggle
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: (!widget.isSubscriber && widget.onOpenPremiumDrawer != null)
                            ? () => widget.onOpenPremiumDrawer?.call()
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n?.dictionaryExportArrangeForA4 ?? 'Arrange for A4',
                                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      l10n?.dictionaryExportArrangeForA4Description ?? 'Optimize layout for A4 printing.',
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Switch(
                                value: _arrangeForA4,
                                onChanged: widget.isSubscriber
                                    ? (value) => setState(() => _arrangeForA4 = value)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: Builder(
                          builder: (context) {
                            final theme = Theme.of(context);
                            final colorScheme = theme.colorScheme;
                            return ElevatedButton(
                              onPressed: _exportButtonOnPressed,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                backgroundColor: _exportButtonLooksDisabled
                                    ? colorScheme.surfaceContainerHighest
                                    : null,
                                foregroundColor: _exportButtonLooksDisabled
                                    ? colorScheme.onSurface.withValues(alpha: 0.38)
                                    : null,
                              ),
                              child: _isExporting
                                  ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                )
                                  : Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        const Icon(Icons.file_download),
                                        const SizedBox(width: 8),
                                        Text(
                                          l10n?.dictionaryExportButton ?? 'Export',
                                          style: TextStyle(
                                            fontSize: AppTypography.scaleFontSize(16),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                            );
                          },
                        ),
                      ),
                      if (_isExporting) ...[
                        const SizedBox(height: 12),
                        Text(
                          l10n?.dictionaryExportPreparingHint ??
                              'Export is prepared. You will be notified when available. You can close this drawer.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                height: 1.35,
                              ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                      if (!widget.isSubscriber) ...[
                        const SizedBox(height: 34),
                        Text(
                          l10n?.dictionaryExportWeeklyLimitReached(
                                _exportLimitForMessage(),
                              ) ??
                              'As a free user you can export up to ${_exportLimitForMessage()} per week. Get premium to get unlimited exports and custom card design.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                      if (!widget.isSubscriber && widget.onOpenPremiumDrawer != null) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => widget.onOpenPremiumDrawer?.call(),
                            icon: const Icon(Icons.workspace_premium, size: 20),
                            label: Text(
                              l10n?.premiumCta ?? 'Get Premium',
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
                        ),
                      ],
                      SizedBox(height: MediaQuery.of(context).padding.bottom + 16),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Helper function to show the export flashcards bottom drawer.
/// Concept IDs are fetched only when the user presses Export.
void showExportFlashcardsDrawer({
  required BuildContext context,
  required Future<List<int>> Function() fetchConceptIds,
  required String? nativeLanguageCode,
  required String? learningLanguageCode,
  required List<Language> allLanguages,
  bool isSubscriber = true,
  VoidCallback? onOpenPremiumDrawer,
  List<String>? learningScriptCodes,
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
      ),
    ),
  );
}
