import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/profile/data/ai_models_service.dart';
import 'package:archipelago/src/features/profile/domain/ai_models.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_model_picker_row.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

typedef SettingsAiModelsLoader = Future<AiModels> Function();
typedef SettingsAiModelsSaver = Future<AiModels> Function({
  String? textModel,
  String? imageModel,
  int? userId,
});

/// Settings → App: the card model (texts) and image model to show, the newest by
/// default; older versions fill in. A kind with a single model is hidden.
class SettingsAppAiModelsSection extends StatefulWidget {
  const SettingsAppAiModelsSection({super.key, this.load, this.save});

  final SettingsAiModelsLoader? load;
  final SettingsAiModelsSaver? save;

  @override
  State<SettingsAppAiModelsSection> createState() =>
      _SettingsAppAiModelsSectionState();
}

class _SettingsAppAiModelsSectionState extends State<SettingsAppAiModelsSection> {
  AiModels? _models;
  String? _savingKind;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final models = await (widget.load ?? AiModelsService.get)();
      if (mounted) setState(() => _models = models);
    } catch (_) {
      // No picker without the options; the content follows the newest model.
    }
  }

  int? _userId() {
    try {
      return context.read<AuthProvider>().currentUser?.id;
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _select(String kind, String model) async {
    final current = _models;
    if (current == null || _savingKind != null) return;
    final choice = kind == 'text' ? current.text : current.image;
    if (choice.selected == model) return;
    setState(() => _savingKind = kind);
    try {
      final save = widget.save ?? AiModelsService.update;
      final userId = _userId();
      final updated = await save(
        textModel: kind == 'text' ? model : null,
        imageModel: kind == 'image' ? model : null,
        userId: userId,
      );
      if (mounted) setState(() => _models = updated);
    } catch (e) {
      if (mounted) {
        AppSnackbar.showNeutralAt(context, message: e.toString(), preferBelow: true);
      }
    } finally {
      if (mounted) setState(() => _savingKind = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final models = _models;
    if (models == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (models.text.options.length > 1)
          _picker(
            kind: 'text',
            pickerKey: 'settings-ai-text-model',
            label: l10n.settingsCardModelLabel,
            description: l10n.settingsCardModelDescription,
            newestLabel: l10n.settingsModelNewest,
            choice: models.text,
          ),
        if (models.image.options.length > 1)
          _picker(
            kind: 'image',
            pickerKey: 'settings-ai-image-model',
            label: l10n.settingsImageModelLabel,
            description: l10n.settingsImageModelDescription,
            newestLabel: l10n.settingsModelNewest,
            choice: models.image,
          ),
      ],
    );
  }

  /// "Newest" and the newest model are one entry: "gpt-6.1-terra (newest)",
  /// which follows the newest model. The older models come after it.
  Widget _picker({
    required String kind,
    required String pickerKey,
    required String label,
    required String description,
    required String newestLabel,
    required AiModelChoice choice,
  }) {
    final newestModel = choice.options.first;
    final options = [
      SettingsModelOption(
        value: AiModelChoice.newest,
        name: newestModel,
        newest: true,
      ),
      for (final model in choice.options.skip(1))
        SettingsModelOption(value: model, name: model),
    ];
    final pinned = choice.selected;
    final selected = pinned == newestModel || !choice.options.contains(pinned)
        ? AiModelChoice.newest
        : pinned;
    return SettingsModelPickerRow(
      pickerKey: pickerKey,
      label: label,
      description: description,
      newestLabel: newestLabel,
      options: options,
      selected: selected,
      saving: _savingKind == kind,
      enabled: _savingKind == null,
      onSelected: (model) => _select(kind, model),
    );
  }
}
