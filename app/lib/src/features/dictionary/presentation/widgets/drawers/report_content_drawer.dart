import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/dictionary/data/content_report_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart' show AppSnackbar;
import 'package:archipelago/src/core/api/api_exceptions.dart';

part 'report_content_drawer_support.dart';

/// Draggable bottom sheet to report dictionary card content.
class ReportContentDrawer extends StatefulWidget {
  final PairedDictionaryItem item;
  final ScrollController scrollController;

  const ReportContentDrawer({
    super.key,
    required this.item,
    required this.scrollController,
  });

  @override
  State<ReportContentDrawer> createState() => _ReportContentDrawerState();
}

class _ReportContentDrawerState extends State<ReportContentDrawer> {
  final TextEditingController _detailsController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  late String _reasonCode;
  XFile? _pickedFile;
  /// Kept in sync with [_pickedFile] so we can persist on [dispose] without awaiting.
  Uint8List? _screenshotBytesForDraft;
  String? _screenshotFilenameForDraft;
  bool _submitting = false;
  /// When true, skip persisting draft (successful submit already cleared cache).
  bool _skipDraftPersistence = false;

  bool _loading = true;
  bool _loadError = false;
  ContentReportMe? _latest;

  @override
  void initState() {
    super.initState();
    _reasonCode = kContentReportReasonCodes.first;
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final me = await ContentReportService.fetchMe(
        conceptId: widget.item.conceptId,
      );
      if (!mounted) return;
      final pending = me != null && _isPendingStatus(me.status);
      if (!pending) {
        _applyDraftFromCache();
      }
      setState(() {
        _latest = me;
        _loading = false;
        _loadError = false;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() {
        _loadError = true;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadError = true;
        _loading = false;
      });
    }
  }

  void _applyDraftFromCache() {
    final draft = _ReportDraftCache.take(widget.item.conceptId);
    if (draft == null) return;
    if (kContentReportReasonCodes.contains(draft.reasonCode)) {
      _reasonCode = draft.reasonCode;
    }
    _detailsController.text = draft.detailsText;
    final bytes = draft.screenshotBytes;
    if (bytes != null && bytes.isNotEmpty) {
      final name = draft.screenshotFilename ?? 'screenshot.jpg';
      _screenshotBytesForDraft = bytes;
      _screenshotFilenameForDraft = name;
      _pickedFile = XFile.fromData(
        bytes,
        name: name,
        mimeType: 'image/jpeg',
      );
    }
  }

  Future<void> _retryLoad() async {
    setState(() {
      _loadError = false;
      _loading = true;
    });
    await _bootstrap();
  }

  @override
  void dispose() {
    if (!_skipDraftPersistence) {
      _persistDraftIfNeeded();
    }
    _detailsController.dispose();
    super.dispose();
  }

  void _persistDraftIfNeeded() {
    final id = widget.item.conceptId;
    if (id <= 0) return;

    final defaultReason = kContentReportReasonCodes.first;
    final details = _detailsController.text.trim();
    final hasScreenshot =
        _screenshotBytesForDraft != null && _screenshotBytesForDraft!.isNotEmpty;

    final isEmpty = _reasonCode == defaultReason && details.isEmpty && !hasScreenshot;
    if (isEmpty) {
      _ReportDraftCache.remove(id);
      return;
    }

    _ReportDraftCache.put(
      conceptId: id,
      reasonCode: _reasonCode,
      detailsText: _detailsController.text,
      screenshotBytes: hasScreenshot ? _screenshotBytesForDraft : null,
      screenshotFilename: hasScreenshot ? _screenshotFilenameForDraft : null,
    );
  }

  Future<void> _pickImage() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (!mounted || x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    setState(() {
      _pickedFile = x;
      _screenshotBytesForDraft = Uint8List.fromList(bytes);
      _screenshotFilenameForDraft = x.name;
    });
  }

  void _clearScreenshot() {
    setState(() {
      _pickedFile = null;
      _screenshotBytesForDraft = null;
      _screenshotFilenameForDraft = null;
    });
  }

  Future<void> _submit(BuildContext context) async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context)!;
    if (widget.item.conceptId <= 0) {
      AppSnackbar.showError(context, l10n.reportErrorGeneric);
      return;
    }
    final src = widget.item.sourceCard;
    final tgt = widget.item.targetCard;
    final lemmaSourceId =
        (src != null && src.id > 0) ? src.id : null;
    final lemmaTargetId =
        (tgt != null && tgt.id > 0) ? tgt.id : null;

    setState(() => _submitting = true);
    try {
      List<int>? bytes;
      String? name;
      if (_screenshotBytesForDraft != null &&
          _screenshotBytesForDraft!.isNotEmpty) {
        bytes = _screenshotBytesForDraft;
        name = _screenshotFilenameForDraft ?? 'screenshot.jpg';
      } else if (_pickedFile != null) {
        bytes = await _pickedFile!.readAsBytes();
        name = _pickedFile!.name;
      }
      await ContentReportService.submit(
        conceptId: widget.item.conceptId,
        lemmaSourceId: lemmaSourceId,
        lemmaTargetId: lemmaTargetId,
        reasonCode: _reasonCode,
        reasonText: _detailsController.text,
        screenshotBytes: bytes,
        screenshotFilename: name,
      );
      if (!context.mounted) return;
      _skipDraftPersistence = true;
      _ReportDraftCache.remove(widget.item.conceptId);
      Navigator.of(context).pop();
      AppSnackbar.showSuccess(context, l10n.reportSentSuccess);
    } on ApiException catch (e) {
      if (!context.mounted) return;
      AppSnackbar.showError(
        context,
        e.message.isNotEmpty ? e.message : l10n.reportErrorGeneric,
      );
    } catch (_) {
      if (!context.mounted) return;
      AppSnackbar.showError(context, l10n.reportErrorGeneric);
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  List<Widget> _buildOutcomeSummary(
    AppLocalizations l10n,
    ThemeData theme,
    ContentReportMe me,
  ) {
    final text = me.status == 'resolved'
        ? l10n.reportOutcomeResolved
        : l10n.reportOutcomeDismissed;
    return [
      Text(
        text,
        style: theme.textTheme.bodyLarge,
      ),
      const SizedBox(height: 24),
    ];
  }

  List<Widget> _buildFormFields(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    MediaQueryData mq,
    void Function() unfocusKeyboard,
  ) {
    return [
      Text(
        l10n.reportReasonLabel,
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      InputDecorator(
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          isDense: true,
          contentPadding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _reasonCode,
            isExpanded: true,
            items: kContentReportReasonCodes
                .map(
                  (c) => DropdownMenuItem(
                    value: c,
                    child: Text(_reasonLabel(l10n, c)),
                  ),
                )
                .toList(),
            onChanged: _submitting
                ? null
                : (v) {
                    if (v != null) {
                      setState(() => _reasonCode = v);
                    }
                  },
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text(
        l10n.reportDetailsLabel,
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _detailsController,
        enabled: !_submitting,
        maxLines: 4,
        minLines: 3,
        textCapitalization: TextCapitalization.sentences,
        scrollPadding: EdgeInsets.only(
          bottom: mq.viewInsets.bottom + 120,
        ),
        onTapOutside: (_) => unfocusKeyboard(),
        decoration: const InputDecoration(
          border: OutlineInputBorder(),
          isDense: true,
          alignLabelWithHint: true,
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          OutlinedButton.icon(
            onPressed: _submitting ? null : _pickImage,
            icon: const Icon(Icons.image_outlined, size: 20),
            label: Text(l10n.reportAddScreenshot),
          ),
          if (_pickedFile != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: _submitting ? null : _clearScreenshot,
              child: Text(l10n.reportRemoveScreenshot),
            ),
          ],
        ],
      ),
      if (_pickedFile != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _pickedFile!.name,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _submitting ? null : () => _submit(context),
        child: _submitting
            ? Text(l10n.reportSubmitting)
            : Text(l10n.reportSubmit),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final mq = MediaQuery.of(context);
    final bottomSafe = mq.padding.bottom;
    final surface = theme.colorScheme.surface;

    void unfocusKeyboard() {
      FocusManager.instance.primaryFocus?.unfocus();
    }

    final Widget body;
    if (_loading) {
      body = const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      );
    } else if (_loadError) {
      body = ListView(
        controller: widget.scrollController,
        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + bottomSafe),
        children: [
          const SizedBox(height: 24),
          Text(
            l10n.reportLoadError,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _retryLoad,
            child: Text(l10n.reportRetry),
          ),
        ],
      );
    } else {
      final me = _latest;
      if (me != null && _isPendingStatus(me.status)) {
        body = ListView(
          controller: widget.scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + bottomSafe),
          children: [
            const SizedBox(height: 12),
            Text(
              l10n.reportPendingIntroTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              l10n.reportPendingIntroBody,
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.45,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.92),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              l10n.reportDetailsSectionTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.55,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: theme.colorScheme.outline.withValues(alpha: 0.22),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PendingDetailRow(
                      icon: Icons.schedule_outlined,
                      label: l10n.reportSubmittedAtLabel,
                      value: _formatReportSubmittedAt(context, me.createdAt),
                      theme: theme,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Divider(
                        height: 1,
                        color: theme.colorScheme.outline.withValues(alpha: 0.18),
                      ),
                    ),
                    _PendingDetailRow(
                      icon: Icons.flag_outlined,
                      label: l10n.reportStatusLabel,
                      value: _reportQueueStatusLabel(l10n, me.status),
                      theme: theme,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Divider(
                        height: 1,
                        color: theme.colorScheme.outline.withValues(alpha: 0.18),
                      ),
                    ),
                    _PendingDetailRow(
                      icon: Icons.label_outline,
                      label: l10n.reportReasonLabel,
                      value: _reasonLabel(l10n, me.reasonCode),
                      theme: theme,
                    ),
                    if (me.reasonText != null &&
                        me.reasonText!.trim().isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Divider(
                          height: 1,
                          color: theme.colorScheme.outline.withValues(alpha: 0.18),
                        ),
                      ),
                      _PendingDetailRow(
                        icon: Icons.edit_note_outlined,
                        label: l10n.reportViewNotesLabel,
                        value: me.reasonText!.trim(),
                        theme: theme,
                      ),
                    ],
                    if (me.hasScreenshot) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Divider(
                          height: 1,
                          color: theme.colorScheme.outline.withValues(alpha: 0.18),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.image_outlined,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            l10n.reportScreenshotLabel,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _PendingReportScreenshot(reportId: me.id),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      } else {
        body = ListView(
          controller: widget.scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + bottomSafe),
          children: [
            const SizedBox(height: 16),
            if (me != null && _isProcessedStatus(me.status))
              ..._buildOutcomeSummary(l10n, theme, me),
            ..._buildFormFields(
              context,
              l10n,
              theme,
              mq,
              unfocusKeyboard,
            ),
          ],
        );
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.reportContentTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

/// Opens the report sheet for a dictionary [item].
Future<void> showReportContentDrawer(
  BuildContext context, {
  required PairedDictionaryItem item,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (sheetContext) {
      final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: DraggableSheetWrapper(
          initialChildSize: 0.9,
          minChildSize: 0.25,
          maxChildSize: 0.9,
          childBuilder: (scrollController) => ReportContentDrawer(
            item: item,
            scrollController: scrollController,
          ),
        ),
      );
    },
  );
}
