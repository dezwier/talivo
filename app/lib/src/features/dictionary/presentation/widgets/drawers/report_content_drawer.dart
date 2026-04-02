import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/features/dictionary/data/content_report_service.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart' show AppSnackbar;
import 'package:archipelago/src/core/api/api_exceptions.dart';

String _reasonLabel(AppLocalizations l10n, String code) {
  switch (code) {
    case 'spam':
      return l10n.reportReasonSpam;
    case 'harassment_or_abuse':
      return l10n.reportReasonHarassment;
    case 'incorrect_or_misleading':
      return l10n.reportReasonIncorrect;
    case 'copyright_or_ip':
      return l10n.reportReasonCopyright;
    case 'duplicate_or_low_quality':
      return l10n.reportReasonDuplicate;
    case 'other':
      return l10n.reportReasonOther;
    default:
      return code;
  }
}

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
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _reasonCode = kContentReportReasonCodes.first;
  }

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final x = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (!mounted) return;
    setState(() => _pickedFile = x);
  }

  Future<void> _submit(BuildContext context) async {
    if (_submitting) return;
    final l10n = AppLocalizations.of(context)!;
    final src = widget.item.sourceCard;
    final tgt = widget.item.targetCard;
    if (src == null || tgt == null || src.id <= 0 || tgt.id <= 0) {
      AppSnackbar.showError(context, l10n.dictionaryLongPressReportDisabled);
      return;
    }

    setState(() => _submitting = true);
    try {
      List<int>? bytes;
      String? name;
      if (_pickedFile != null) {
        bytes = await _pickedFile!.readAsBytes();
        name = _pickedFile!.name;
      }
      await ContentReportService.submit(
        conceptId: widget.item.conceptId,
        lemmaSourceId: src.id,
        lemmaTargetId: tgt.id,
        reasonCode: _reasonCode,
        reasonText: _detailsController.text,
        screenshotBytes: bytes,
        screenshotFilename: name,
      );
      if (!context.mounted) return;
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.reportContentTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: widget.scrollController,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text(
                  l10n.reportReasonLabel,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                InputDecorator(
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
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
                  decoration: InputDecoration(
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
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
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _pickedFile = null),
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
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.7),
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
              ],
            ),
          ),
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
    builder: (context) => DraggableSheetWrapper(
      initialChildSize: 0.58,
      minChildSize: 0.28,
      maxChildSize: 0.92,
      childBuilder: (scrollController) => ReportContentDrawer(
        item: item,
        scrollController: scrollController,
      ),
    ),
  );
}
