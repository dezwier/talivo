import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lfd_settings/lfd_settings.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_latest_model_prompt.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

typedef SettingsCourseModelsLoader = Future<GrammarCatalogList> Function({
  required String learningLanguageCode,
  required String nativeLanguageCode,
});

/// Settings → App, under the learning language: onboard "latest", the newest
/// course model, behind a confirmation.
///
/// Shown only while the user is not on the newest model for the current pair;
/// the model's real name is never shown.
class SettingsAppCourseModelSection extends StatefulWidget {
  const SettingsAppCourseModelSection({
    super.key,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    this.loadCatalog,
    this.onboard,
  });

  final String? nativeLanguageCode;
  final String? learningLanguageCode;
  final SettingsCourseModelsLoader? loadCatalog;
  final LatestCourseModelOnboarder? onboard;

  @override
  State<SettingsAppCourseModelSection> createState() =>
      _SettingsAppCourseModelSectionState();
}

class _SettingsAppCourseModelSectionState
    extends State<SettingsAppCourseModelSection> {
  bool _updateAvailable = false;
  bool _saving = false;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    GrammarCatalogService.courseModelChanged.addListener(_onModelChanged);
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant SettingsAppCourseModelSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nativeLanguageCode != widget.nativeLanguageCode ||
        oldWidget.learningLanguageCode != widget.learningLanguageCode) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    GrammarCatalogService.courseModelChanged.removeListener(_onModelChanged);
    super.dispose();
  }

  void _onModelChanged() => unawaited(_load());

  Future<void> _load() async {
    final learning = widget.learningLanguageCode?.trim() ?? '';
    final native = widget.nativeLanguageCode?.trim() ?? '';
    final seq = ++_loadSeq;
    if (learning.isEmpty || native.isEmpty) {
      if (!mounted) return;
      setState(() => _updateAvailable = false);
      return;
    }
    bool updateAvailable;
    try {
      final loader = widget.loadCatalog ?? GrammarCatalogService.getCatalog;
      final catalog = await loader(
        learningLanguageCode: learning,
        nativeLanguageCode: native,
      );
      updateAvailable = catalog.updateAvailable;
    } catch (_) {
      updateAvailable = false;
    }
    if (!mounted || seq != _loadSeq) return;
    setState(() => _updateAvailable = updateAvailable);
  }

  Future<void> _onboard() async {
    if (_saving) return;
    final confirmed = await showLatestCourseModelDialog(context);
    if (!mounted || !confirmed) return;
    setState(() => _saving = true);
    final ok = await onboardLatestCourseModel(context, onboard: widget.onboard);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok) _updateAvailable = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_updateAvailable) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SettingsFormStyles.settingsRow(
        context: context,
        label: l10n.settingsCourseModelLabel,
        description: l10n.settingsCourseModelDescription,
        control: Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton(
            key: const ValueKey<String>('settings-course-latest'),
            onPressed: _saving ? null : _onboard,
            child: Text(l10n.courseLatestModelOnboard),
          ),
        ),
      ),
    );
  }
}
