part of 'report_content_drawer.dart';

/// In-memory drafts for the report form, keyed by [conceptId].
/// Evicted after [_kReportDraftTtl] so reopening the same card soon restores input.
class _ReportDraft {
  _ReportDraft({
    required this.reasonCode,
    required this.detailsText,
    required this.savedAt,
    this.screenshotBytes,
    this.screenshotFilename,
  });

  final String reasonCode;
  final String detailsText;
  final Uint8List? screenshotBytes;
  final String? screenshotFilename;
  final DateTime savedAt;
}

class _ReportDraftCache {
  _ReportDraftCache._();

  static final Map<int, _ReportDraft> _byConceptId = {};
  static const Duration _kReportDraftTtl = Duration(hours: 24);

  static void _evictExpired() {
    final now = DateTime.now();
    _byConceptId.removeWhere(
      (_, d) => now.difference(d.savedAt) > _kReportDraftTtl,
    );
  }

  static _ReportDraft? take(int conceptId) {
    if (conceptId <= 0) return null;
    _evictExpired();
    final d = _byConceptId[conceptId];
    if (d == null) return null;
    if (DateTime.now().difference(d.savedAt) > _kReportDraftTtl) {
      _byConceptId.remove(conceptId);
      return null;
    }
    return d;
  }

  static void put({
    required int conceptId,
    required String reasonCode,
    required String detailsText,
    Uint8List? screenshotBytes,
    String? screenshotFilename,
  }) {
    if (conceptId <= 0) return;
    _byConceptId[conceptId] = _ReportDraft(
      reasonCode: reasonCode,
      detailsText: detailsText,
      screenshotBytes: screenshotBytes,
      screenshotFilename: screenshotFilename,
      savedAt: DateTime.now(),
    );
  }

  static void remove(int conceptId) {
    _byConceptId.remove(conceptId);
  }
}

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

/// Matches create screen / topic edit sheet outline fields (8px radius, subtle border).
InputDecoration _buildCreateStyleInputDecoration(
  BuildContext context, {
  bool alignLabelWithHint = false,
}) {
  final outlineColor = Theme.of(context).brightness == Brightness.light
      ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
      : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5);

  OutlineInputBorder outlineBorder({Color? color, double width = 1}) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(
        color: color ?? outlineColor,
        width: width,
      ),
    );
  }

  return InputDecoration(
    isDense: true,
    alignLabelWithHint: alignLabelWithHint,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: outlineBorder(),
    enabledBorder: outlineBorder(),
    disabledBorder: outlineBorder(),
    focusedBorder: outlineBorder(
      color: Theme.of(context).colorScheme.primary,
      width: 2,
    ),
    errorBorder: outlineBorder(color: Theme.of(context).colorScheme.error),
    focusedErrorBorder: outlineBorder(
      color: Theme.of(context).colorScheme.error,
      width: 2,
    ),
  );
}

bool _isPendingStatus(String status) =>
    status == 'new' || status == 'in_review';

bool _isProcessedStatus(String status) =>
    status == 'resolved' || status == 'dismissed';

String _reportQueueStatusLabel(AppLocalizations l10n, String status) {
  switch (status) {
    case 'new':
      return l10n.reportStatusValueNew;
    case 'in_review':
      return l10n.reportStatusValueInReview;
    default:
      return status;
  }
}

/// [at] is already the user's local wall time (see [ContentReportMe.createdAt] parsing).
String _formatReportSubmittedAt(BuildContext context, DateTime at) {
  final locale = Localizations.localeOf(context).toString();
  return DateFormat.yMMMd(locale).add_Hm().format(at);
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
                  letterSpacing: 0.12,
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

class _PendingReportScreenshot extends StatefulWidget {
  const _PendingReportScreenshot({required this.reportId});

  final int reportId;

  @override
  State<_PendingReportScreenshot> createState() =>
      _PendingReportScreenshotState();
}

class _PendingReportScreenshotState extends State<_PendingReportScreenshot> {
  late final Future<Uint8List?> _future = _load();

  Future<Uint8List?> _load() async {
    try {
      return await ContentReportService.fetchScreenshotBytes(
        reportId: widget.reportId,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) {
          return Text(
            l10n.reportScreenshotLoadFailed,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.4,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth;
                if (w <= 0) {
                  return const SizedBox.shrink();
                }
                return Image.memory(
                  bytes,
                  width: w,
                  fit: BoxFit.fitWidth,
                  alignment: Alignment.topCenter,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                );
              },
            ),
          ),
        );
      },
    );
  }
}
