import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Bottom drawer for confirming export of completed concepts as flashcards (A7).
/// Uses the first two visible languages from dictionary visibility settings (first = front, second = back).
/// Concept IDs are fetched only when the user presses Export.
class ExportFlashcardsDrawer extends StatefulWidget {
  /// Called when user presses Export; returns concept IDs matching current filters.
  final Future<List<int>> Function() fetchConceptIds;
  /// User's native language code (front of cards).
  final String? nativeLanguageCode;
  /// User's learning language code (back of cards).
  final String? learningLanguageCode;

  final ScrollController? scrollController;

  /// When false and [onOpenMembershipDrawer] is set, a "Become member" button is shown below Export.
  final bool isSubscriber;
  /// Called when user taps "Become member"; typically closes this drawer and opens membership drawer.
  final VoidCallback? onOpenMembershipDrawer;

  const ExportFlashcardsDrawer({
    super.key,
    required this.fetchConceptIds,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    this.scrollController,
    this.isSubscriber = true,
    this.onOpenMembershipDrawer,
  });

  @override
  State<ExportFlashcardsDrawer> createState() => _ExportFlashcardsDrawerState();
}

class _ExportFlashcardsDrawerState extends State<ExportFlashcardsDrawer> {
  bool _isExporting = false;
  late bool _arrangeForA4;
  late bool _addTitleCard;
  List<int>? _conceptIds;
  bool _loadingCount = true;

  bool _exportQuotaLoading = true;
  int? _exportRemainingThisWeek;

  static const int _minCardsForTitleCard = 6;

  @override
  void initState() {
    super.initState();
    _arrangeForA4 = widget.isSubscriber;
    _addTitleCard = widget.isSubscriber;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadConceptCount();
      if (!widget.isSubscriber) _loadExportQuota();
    });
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
    if (!mounted) return;
    setState(() {
      _exportQuotaLoading = false;
      if (result['success'] == true) {
        final data = result['data'] as Map<String, dynamic>?;
        _exportRemainingThisWeek = data?['remaining_this_week'] as int?;
      }
    });
  }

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
    if (!widget.isSubscriber && widget.onOpenMembershipDrawer != null) {
      return () => widget.onOpenMembershipDrawer?.call();
    }
    return null;
  }

  bool get _exportButtonLooksDisabled =>
      !widget.isSubscriber && !_exportButtonEnabled;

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

    setState(() => _isExporting = true);

    try {
      AppSnackbar.showSuccessShort(
        context,
        l10n?.dictionaryExporting ?? 'Exporting…',
      );

      final result = await FlashcardExportService.exportFlashcardsPdf(
        conceptIds: conceptIds,
        languagesFront: [native],
        languagesBack: [learning],
        arrangeForA4: _arrangeForA4,
        includeTitleCard: _canAddTitleCard && _addTitleCard,
      );

      if (!mounted) return;

      setState(() => _isExporting = false);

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
      setState(() => _isExporting = false);
      final l10nCatch = AppLocalizations.of(context);
      AppSnackbar.showError(
        context,
        l10nCatch?.dictionaryExportError(e.toString()) ?? 'Export error: $e',
      );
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
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      // Info box (same style as generate: primaryContainer = grey/muted)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.primary.withOpacity(0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    l10n?.dictionaryExportWhatWillBeExported ?? 'What will be exported',
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              l10n?.dictionaryExportDescription ?? 'Completed concepts as flashcards (front/back).',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 8),
                            if (canExport) ...[
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  Text(
                                    l10n?.dictionaryExportFrontLabel ?? 'Front',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      (widget.nativeLanguageCode ?? '').toUpperCase(),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Text(
                                    l10n?.dictionaryExportBackLabel ?? 'Back',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      (widget.learningLanguageCode ?? '').toUpperCase(),
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              Text(
                                l10n?.dictionarySetNativeAndLearningLanguageToExport ?? 'Set native and learning language to export',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: Theme.of(context).colorScheme.error,
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      // Add title card toggle
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: (!widget.isSubscriber && widget.onOpenMembershipDrawer != null)
                            ? () => widget.onOpenMembershipDrawer?.call()
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.5),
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
                        onTap: (!widget.isSubscriber && widget.onOpenMembershipDrawer != null)
                            ? () => widget.onOpenMembershipDrawer?.call()
                            : null,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.5),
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
                      if (!widget.isSubscriber) ...[
                        const SizedBox(height: 34),
                        Text(
                          l10n?.dictionaryExportWeeklyLimitReached ?? 'As a free user you can export once per week. Get premium to get unlimited exports and custom card design.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                      if (!widget.isSubscriber && widget.onOpenMembershipDrawer != null) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => widget.onOpenMembershipDrawer?.call(),
                            icon: const Icon(Icons.workspace_premium, size: 20),
                            label: Text(
                              l10n?.membershipBecomeMember ?? 'Become a member',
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
  bool isSubscriber = true,
  VoidCallback? onOpenMembershipDrawer,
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
        scrollController: scrollController,
        isSubscriber: isSubscriber,
        onOpenMembershipDrawer: onOpenMembershipDrawer,
      ),
    ),
  );
}
