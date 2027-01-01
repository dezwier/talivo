import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_reset_signal.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_restart_helper.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Settings row "Reset course": after a confirmation, the learner's Course progress for the
/// current language pair starts over (the cards stay), the Course board loads again, and answers
/// still waiting on the device for that board's cards are dropped so they cannot bring it back.
/// While a newer version of the course is ready, the row is "New course available" and starts that.
/// Without a connection it is off and says it needs one.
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

  late final CourseResetSignal _signal = widget.signal ?? CourseResetSignal.instance;

  /// A newer version of the pair's course is ready to start.
  bool _hasNew = false;

  @override
  void initState() {
    super.initState();
    _signal.addListener(_checkNew); // started or reset elsewhere: the row follows
    unawaited(_checkNew());
  }

  @override
  void dispose() {
    _signal.removeListener(_checkNew);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant CourseResetRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId == widget.userId &&
        oldWidget.nativeLanguageCode == widget.nativeLanguageCode &&
        oldWidget.learningLanguageCode == widget.learningLanguageCode) {
      return;
    }
    _hasNew = false;
    unawaited(_checkNew());
  }

  Future<void> _checkNew() async {
    final (userId, native, learning) = (widget.userId, widget.nativeLanguageCode, widget.learningLanguageCode);
    if (native == null || native.isEmpty || learning == null || learning.isEmpty) return;
    int? generation;
    try {
      generation = await widget.service.newGeneration(nativeLanguage: native, learningLanguage: learning);
    } catch (_) {
      return; // offline: the row stays as it is
    }
    if (!mounted ||
        userId != widget.userId ||
        native != widget.nativeLanguageCode ||
        learning != widget.learningLanguageCode) {
      return;
    }
    setState(() => _hasNew = generation != null);
  }

  String _languageName(BuildContext context, String code) => getLanguageDisplayName(
        context,
        Language(code: code, name: code.toUpperCase(), hasGender: false, hasMultipleArticles: false),
      );

  Future<void> _reset(String native, String learning) async {
    final l10n = AppLocalizations.of(context)!;
    final startNew = _hasNew;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(startNew ? l10n.newCourseTitle(_languageName(dialog, learning)) : l10n.settingsCourseResetTitle),
        content: Text(
          startNew ? l10n.newCourseBody : l10n.settingsCourseResetBody(_languageName(dialog, learning)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialog).pop(false), child: Text(l10n.commonCancelButton)),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            style: startNew
                ? null
                : FilledButton.styleFrom(
                    backgroundColor: Theme.of(dialog).colorScheme.error,
                    foregroundColor: Theme.of(dialog).colorScheme.onError,
                  ),
            child: Text(startNew ? l10n.newCourseStart : l10n.settingsCourseResetConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await restartCourse(
        service: widget.service,
        userId: widget.userId,
        native: native,
        learning: learning,
        startNew: startNew,
        signal: _signal,
      );
      if (mounted) {
        AppSnackbar.showSuccess(context, startNew ? l10n.newCourseStarted : l10n.settingsCourseResetDone);
      }
    } catch (_) {
      if (mounted) {
        AppSnackbar.showError(context, startNew ? l10n.newCourseFailed : l10n.settingsCourseResetFailed);
      }
      unawaited(_checkNew()); // the new course may be gone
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
    final online = context.watch<ConnectivityProvider>().isOnline;
    final onPressed = _busy || !online ? null : () => _reset(native, learning);
    return SettingsFormStyles.settingsRow(
      context: context,
      label: _hasNew ? l10n.newCourseSettingsLabel : l10n.settingsCourseResetLabel,
      description: !online
          ? l10n.needsConnection
          : _hasNew
              ? l10n.newCourseSettingsDescription
              : l10n.settingsCourseResetDescription,
      control: Align(
        alignment: Alignment.centerRight,
        child: _hasNew
            ? FilledButton(
                onPressed: onPressed,
                child: Text(l10n.newCourseSettingsStart),
              )
            : OutlinedButton(
          onPressed: onPressed,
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
