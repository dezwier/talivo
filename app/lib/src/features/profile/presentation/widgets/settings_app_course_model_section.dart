import 'dart:async';

import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_model_picker_row.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

typedef SettingsCourseModelsLoader = Future<GrammarCatalogList> Function({
  required String learningLanguageCode,
  required String nativeLanguageCode,
});

/// Moves the user's course to [model], progress included.
typedef SettingsCourseModelSwitcher = Future<void> Function(String model);

/// Settings → App, under the learning language: the course model for this
/// language pair. New users start on the newest; a pinned course stays on its
/// model until the user picks another here (the Course tab asks once per new
/// model). Hidden while the pair has a single model.
class SettingsAppCourseModelSection extends StatefulWidget {
  const SettingsAppCourseModelSection({
    super.key,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    this.loadCatalog,
    this.switchModel,
  });

  final String? nativeLanguageCode;
  final String? learningLanguageCode;
  final SettingsCourseModelsLoader? loadCatalog;
  final SettingsCourseModelSwitcher? switchModel;

  @override
  State<SettingsAppCourseModelSection> createState() =>
      _SettingsAppCourseModelSectionState();
}

class _SettingsAppCourseModelSectionState
    extends State<SettingsAppCourseModelSection> {
  GrammarCatalogList? _catalog;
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
    GrammarCatalogList? catalog;
    if (learning.isNotEmpty && native.isNotEmpty) {
      try {
        final loader = widget.loadCatalog ?? GrammarCatalogService.getCatalog;
        catalog = await loader(
          learningLanguageCode: learning,
          nativeLanguageCode: native,
        );
      } catch (_) {
        catalog = null;
      }
    }
    if (!mounted || seq != _loadSeq) return;
    setState(() => _catalog = catalog);
  }

  Future<void> _select(String model) async {
    final catalog = _catalog;
    if (catalog == null || _saving || model == catalog.catalogModel) return;
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey<String>('settings-course-model-dialog'),
        title: Text(l10n.settingsCourseModelSwitchTitle),
        content: Text(l10n.settingsCourseModelSwitchBody(model)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.commonCancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.settingsCourseModelSwitch),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      final switchModel = widget.switchModel ??
          (m) => GrammarCatalogService.onboardCatalog(model: m);
      await switchModel(model);
      if (mounted) {
        AppSnackbar.showSuccess(context, l10n.settingsCourseModelSwitched(model));
      }
    } catch (_) {
      if (mounted) {
        AppSnackbar.showError(context, l10n.settingsCourseModelSwitchFailed);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    // A default switcher bumps courseModelChanged, which reloads; an injected
    // one may not.
    if (widget.switchModel != null) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    if (catalog == null || catalog.catalogModels.length < 2) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final latest = catalog.latestCatalogModel ?? catalog.catalogModels.first;
    return SettingsModelPickerRow(
      pickerKey: 'settings-course-model',
      label: l10n.settingsCourseModelLabel,
      description: l10n.settingsCourseModelDescription,
      newestLabel: l10n.settingsModelNewest,
      options: [
        for (final model in catalog.catalogModels)
          SettingsModelOption(value: model, name: model, newest: model == latest),
      ],
      selected: catalog.catalogModel ?? latest,
      saving: _saving,
      enabled: !_saving,
      onSelected: _select,
    );
  }
}
