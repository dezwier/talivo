import 'package:flutter/material.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/dictionary/data/content_report_service.dart';
import 'package:archipelago/src/features/profile/data/user_relationship_service.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

String _reasonLabel(String code) {
  switch (code) {
    case 'spam':
      return 'Spam';
    case 'harassment_or_abuse':
      return 'Harassment or abuse';
    case 'incorrect_or_misleading':
      return 'Incorrect or misleading';
    case 'copyright_or_ip':
      return 'Copyright or IP';
    case 'duplicate_or_low_quality':
      return 'Duplicate or low quality';
    case 'other':
      return 'Other';
    default:
      return code;
  }
}

String _statusLabel(String status) {
  switch (status) {
    case 'new':
      return 'New';
    case 'in_review':
      return 'In review';
    case 'resolved':
      return 'Resolved';
    case 'dismissed':
      return 'Dismissed';
    default:
      return status;
  }
}

class UserReportDrawer extends StatefulWidget {
  const UserReportDrawer({
    super.key,
    required this.targetUser,
    required this.scrollController,
  });

  final User targetUser;
  final ScrollController scrollController;

  @override
  State<UserReportDrawer> createState() => _UserReportDrawerState();
}

class _UserReportDrawerState extends State<UserReportDrawer> {
  final TextEditingController _detailsController = TextEditingController();
  String _reasonCode = kContentReportReasonCodes.first;
  bool _blockUser = false;
  bool _submitting = false;
  bool _loading = true;
  bool _loadError = false;
  ContentReportMe? _latest;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final me = await ContentReportService.fetchMe(
        reportTargetType: 'user',
        reportedUserId: widget.targetUser.id,
      );
      if (!mounted) return;
      if (me != null && me.reasonText != null && me.reasonText!.trim().isNotEmpty) {
        _detailsController.text = me.reasonText!;
      }
      if (me != null && kContentReportReasonCodes.contains(me.reasonCode)) {
        _reasonCode = me.reasonCode;
      }
      setState(() {
        _latest = me;
        _loading = false;
        _loadError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = true;
      });
    }
  }

  bool _isPending(String status) => status == 'new' || status == 'in_review';
  bool _isProcessed(String status) => status == 'resolved' || status == 'dismissed';

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await ContentReportService.submit(
        conceptId: 0,
        reportTargetType: 'user',
        reportedUserId: widget.targetUser.id,
        reasonCode: _reasonCode,
        reasonText: _detailsController.text,
      );
      if (_blockUser) {
        await UserRelationshipService.blockUser(widget.targetUser.id);
      }
      if (!mounted) return;
      Navigator.of(context).pop(_blockUser);
      AppSnackbar.showSuccess(context, 'Report submitted');
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _cancelPendingReport() async {
    final me = _latest;
    if (me == null || me.status != 'new') return;
    setState(() => _submitting = true);
    try {
      await ContentReportService.cancelMyReport(reportId: me.id);
      if (!context.mounted) return;
      await _bootstrap();
      if (!context.mounted) return;
      AppSnackbar.showSuccess(context, 'Report cancelled');
    } catch (e) {
      if (!context.mounted) return;
      AppSnackbar.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final me = _latest;
    final showPendingSummary = me != null && _isPending(me.status);
    final showProcessedNotice = me != null && _isProcessed(me.status);
    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Text('Report user', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('@${widget.targetUser.username}', style: theme.textTheme.bodyMedium),
        const SizedBox(height: 16),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_loadError)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Could not load existing report state.'),
          )
        else ...[
          if (showPendingSummary) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Your report has already been submitted and is currently being reviewed.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.4,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.92),
                ),
              ),
            ),
            Card(
              elevation: 0,
              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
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
                      icon: Icons.flag_outlined,
                      label: 'Status',
                      value: _statusLabel(me.status),
                      theme: theme,
                    ),
                    const SizedBox(height: 8),
                    _PendingDetailRow(
                      icon: Icons.label_outline,
                      label: 'Reason',
                      value: _reasonLabel(me.reasonCode),
                      theme: theme,
                    ),
                    if (me.reasonText != null && me.reasonText!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _PendingDetailRow(
                        icon: Icons.edit_note_outlined,
                        label: 'Details',
                        value: me.reasonText!.trim(),
                        theme: theme,
                      ),
                    ],
                    if (me.status == 'new') ...[
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _submitting ? null : _cancelPendingReport,
                        child: const Text('Cancel report'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ] else ...[
            if (showProcessedNotice)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  me.status == 'resolved'
                      ? 'Previous report was resolved. You can submit a new report below.'
                      : 'Previous report was ${_statusLabel(me.status).toLowerCase()}. You can submit a new report below.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            Text(
              'Reason',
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
                        (c) => DropdownMenuItem<String>(
                          value: c,
                          child: Text(_reasonLabel(c)),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _reasonCode = v ?? _reasonCode),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _detailsController,
              enabled: !_submitting,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Details',
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              value: _blockUser,
              onChanged: _submitting ? null : (v) => setState(() => _blockUser = v ?? false),
              contentPadding: EdgeInsets.zero,
              title: const Text('Also block this user'),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Blocking prevents this user from sending you sharing requests for cards and topic islands.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _submitting ? null : _submit,
              child: Text(_submitting ? 'Submitting...' : 'Submit report'),
            ),
          ],
        ],
      ],
    );
  }
}

class _PendingDetailRow extends StatelessWidget {
  const _PendingDetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.theme,
  });

  final IconData icon;
  final String label;
  final String value;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            icon,
            size: 18,
            color: theme.colorScheme.primary.withValues(alpha: 0.88),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.58),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> showUserReportDrawer(
  BuildContext context, {
  required User targetUser,
  required void Function(bool blockedUser) onClose,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final bottomInset = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: DraggableSheetWrapper(
          initialChildSize: 0.9,
          minChildSize: 0.25,
          maxChildSize: 0.9,
          childBuilder: (scrollController) => Material(
            color: Theme.of(sheetContext).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: UserReportDrawer(
              targetUser: targetUser,
              scrollController: scrollController,
            ),
          ),
        ),
      );
    },
  );
  onClose(result ?? false);
}
