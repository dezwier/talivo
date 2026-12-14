import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/features/dictionary/data/flashcard_export_service.dart';
import 'package:archipelago/src/features/dictionary/domain/flashcard_export.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/flashcard_exports_controller.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lfd_ui/lfd_ui.dart';

/// The user's flashcard exports: progress of the ones being made, ready PDFs to open again,
/// expired or failed ones to make again. Opened from Settings, the export drawer and the
/// export notifications.
void showFlashcardExportsSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useRootNavigator: true,
    builder: (context) => DraggableSheetWrapper(
      childBuilder: (scrollController) => FlashcardExportsSheet(
        scrollController: scrollController,
      ),
    ),
  );
}

class FlashcardExportsSheet extends StatefulWidget {
  const FlashcardExportsSheet({
    super.key,
    this.scrollController,
    this.loadOnOpen = true,
  });

  final ScrollController? scrollController;

  /// False in tests: show what the controller holds without asking the server.
  final bool loadOnOpen;

  @override
  State<FlashcardExportsSheet> createState() => _FlashcardExportsSheetState();
}

class _FlashcardExportsSheetState extends State<FlashcardExportsSheet> {
  final _controller = FlashcardExportsController.instance;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
    if (widget.loadOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    await _controller.refresh(quiet: _controller.loaded);
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on FlashcardExportFailure catch (e) {
      if (mounted) AppSnackbar.showError(context, e.message);
    }
  }

  Future<void> _open(FlashcardExport export) => _run(() => _controller.open(export));

  Future<void> _again(FlashcardExport export) => _run(() => _controller.again(export.id));

  Future<void> _delete(FlashcardExport export) => _run(() => _controller.remove(export.id));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final items = _controller.items;
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          const SheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.exportsTitle,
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
            child: RefreshIndicator(
              onRefresh: () => _controller.refresh(quiet: true),
              child: ListView(
                controller: widget.scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                    16, 4, 16, MediaQuery.of(context).padding.bottom + 24),
                children: [
                  Text(
                    l10n.exportsKeptFor(_controller.retentionDays),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!_controller.loaded && _controller.loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_controller.error != null && items.isEmpty)
                    _Message(text: _controller.error!, icon: Icons.cloud_off_outlined)
                  else if (items.isEmpty)
                    _Message(text: l10n.exportsEmpty, icon: Icons.picture_as_pdf_outlined)
                  else
                    for (final export in items) ...[
                      _ExportTile(
                        export: export,
                        opening: _controller.isOpening(export.id),
                        onOpen: () => _open(export),
                        onAgain: () => _again(export),
                        onDelete: () => _delete(export),
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.icon});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _fileSize(int bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}

class _ExportTile extends StatelessWidget {
  const _ExportTile({
    required this.export,
    required this.opening,
    required this.onOpen,
    required this.onAgain,
    required this.onDelete,
  });

  final FlashcardExport export;
  final bool opening;
  final VoidCallback onOpen;
  final VoidCallback onAgain;
  final VoidCallback onDelete;

  String _statusLine(AppLocalizations l10n, String locale) {
    switch (export.status) {
      case FlashcardExportStatus.queued:
        return l10n.exportStatusQueued;
      case FlashcardExportStatus.running:
        switch (export.stage) {
          case FlashcardExportStage.printing:
            return l10n.exportStatusPrinting(export.cardsDone ?? 0, export.cardsTotal ?? export.cardCount);
          case FlashcardExportStage.saving:
            return l10n.exportStatusSaving;
          case FlashcardExportStage.preparing:
          case FlashcardExportStage.queued:
          case null:
            return l10n.exportStatusPreparing;
        }
      case FlashcardExportStatus.ready:
        return [
          if (export.fileSize != null) _fileSize(export.fileSize!),
          if (export.pageCount != null) l10n.exportPages(export.pageCount!),
          if (export.expiresAt != null)
            l10n.exportExpiresOn(DateFormat.MMMd(locale).format(export.expiresAt!)),
        ].join(' · ');
      case FlashcardExportStatus.failed:
        return l10n.exportStatusFailed;
      case FlashcardExportStatus.expired:
        return l10n.exportStatusExpired;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final cards = export.printedCount ?? export.cardCount;
    final dimmed = export.status == FlashcardExportStatus.expired ||
        export.status == FlashcardExportStatus.failed;
    final statusColor = export.status == FlashcardExportStatus.failed
        ? scheme.error
        : scheme.onSurfaceVariant;

    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: export.status == FlashcardExportStatus.ready && !opening ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Leading(export: export, dimmed: dimmed),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (export.topic != null) ...[
                      Text(
                        export.topic!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                    ],
                    Text(
                      '${l10n.exportCardCount(cards)} · ${export.arrangeForA4 ? 'A4' : 'A7'}'
                      '${export.landscape ? ' · ${l10n.exportLandscapeShort}' : ''}',
                      style: export.topic != null
                          ? theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)
                          : theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        // As printed: the native language (the request's back) is the
                        // card's front, the learning one its back.
                        if (export.languageBack != null)
                          LanguageFlagWidget(languageCode: export.languageBack!, size: 14),
                        if (export.languageFront != null) ...[
                          Icon(Icons.arrow_right_alt, size: 14, color: scheme.onSurfaceVariant),
                          LanguageFlagWidget(languageCode: export.languageFront!, size: 14),
                        ],
                        if (export.createdAt != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              DateFormat.yMMMd(locale).add_jm().format(export.createdAt!),
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _statusLine(l10n, locale),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: statusColor),
                    ),
                    if (export.isActive) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: export.fraction, minHeight: 4),
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      _Action(
                        export: export,
                        opening: opening,
                        onOpen: onOpen,
                        onAgain: onAgain,
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
                onSelected: (_) => onDelete(),
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(export.isActive ? l10n.exportCancel : l10n.exportDelete),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Leading extends StatelessWidget {
  const _Leading({required this.export, required this.dimmed});

  final FlashcardExport export;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (export.status) {
      FlashcardExportStatus.failed => Icons.error_outline,
      FlashcardExportStatus.expired => Icons.history,
      _ => Icons.picture_as_pdf_outlined,
    };
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: dimmed ? scheme.surfaceContainerHigh : scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        icon,
        color: dimmed ? scheme.onSurfaceVariant : scheme.onPrimaryContainer,
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.export,
    required this.opening,
    required this.onOpen,
    required this.onAgain,
  });

  final FlashcardExport export;
  final bool opening;
  final VoidCallback onOpen;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    const compact = VisualDensity(horizontal: -2, vertical: -2);
    switch (export.status) {
      case FlashcardExportStatus.ready:
        return FilledButton.tonalIcon(
          onPressed: opening ? null : onOpen,
          style: FilledButton.styleFrom(visualDensity: compact),
          icon: opening
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.ios_share, size: 18),
          label: Text(l10n.exportOpen),
        );
      case FlashcardExportStatus.failed:
        return OutlinedButton.icon(
          onPressed: onAgain,
          style: OutlinedButton.styleFrom(visualDensity: compact),
          icon: const Icon(Icons.refresh, size: 18),
          label: Text(l10n.exportTryAgain),
        );
      case FlashcardExportStatus.expired:
        return OutlinedButton.icon(
          onPressed: onAgain,
          style: OutlinedButton.styleFrom(visualDensity: compact),
          icon: const Icon(Icons.refresh, size: 18),
          label: Text(l10n.exportAgain),
        );
      case FlashcardExportStatus.queued:
      case FlashcardExportStatus.running:
        return const SizedBox.shrink();
    }
  }
}
