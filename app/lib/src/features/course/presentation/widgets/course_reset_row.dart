import 'package:flutter/material.dart';
import 'package:lfd_settings/lfd_settings.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/learn/data/lesson_outbox_store.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Settings row "Reset course": after a confirmation, the learner's Course progress for the
/// current language pair starts over (the cards stay), the Course board loads again, and answers
/// still waiting on the device for that board's cards are dropped so they cannot bring it back.
class CourseResetRow extends StatefulWidget {
  const CourseResetRow({
    super.key,
    required this.userId,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    this.service = const CourseService(),
    this.signal,
  });

  final int userId;
  final String? nativeLanguageCode;
  final String? learningLanguageCode;
  final CourseService service;

  /// Defaults to [CourseResetSignal.instance].
  final CourseResetSignal? signal;

  @override
  State<CourseResetRow> createState() => _CourseResetRowState();
}

class _CourseResetRowState extends State<CourseResetRow> {
  bool _busy = false;

  String _languageName(BuildContext context, String code) => getLanguageDisplayName(
        context,
        Language(code: code, name: code.toUpperCase(), hasGender: false, hasMultipleArticles: false),
      );

  Future<void> _reset(String native, String learning) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.settingsCourseResetTitle),
        content: Text(l10n.settingsCourseResetBody(_languageName(dialog, learning))),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: Text(l10n.commonCancelButton)),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
              foregroundColor: Theme.of(dialog).colorScheme.onError,
            ),
            child: Text(l10n.settingsCourseResetConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      // The board's cards: their answers waiting in the outbox go with the progress.
      final board = await widget.service.board(nativeLanguage: native, learningLanguage: learning);
      await widget.service.resetProgress(nativeLanguage: native, learningLanguage: learning);
      await LessonOutboxStore.dropTheoryAnswers(
        userId: widget.userId,
        cardIds: {for (final step in board.steps) step.id},
      );
      (widget.signal ?? CourseResetSignal.instance)
          .fire(userId: widget.userId, nativeLanguage: native, learningLanguage: learning);
      if (mounted) AppSnackbar.showSuccess(context, l10n.settingsCourseResetDone);
    } catch (_) {
      if (mounted) AppSnackbar.showError(context, l10n.settingsCourseResetFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final native = widget.nativeLanguageCode;
    final learning = widget.learningLanguageCode;
    if (native == null || native.isEmpty || learning == null || learning.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final error = Theme.of(context).colorScheme.error;
    return SettingsFormStyles.settingsRow(
      context: context,
      label: l10n.settingsCourseResetLabel,
      description: l10n.settingsCourseResetDescription,
      control: Align(
        alignment: Alignment.centerRight,
        child: OutlinedButton(
          onPressed: _busy ? null : () => _reset(native, learning),
          style: OutlinedButton.styleFrom(
            foregroundColor: error,
            side: BorderSide(color: error.withValues(alpha: 0.6)),
          ),
          child: Text(l10n.settingsCourseResetConfirm),
        ),
      ),
    );
  }
}
