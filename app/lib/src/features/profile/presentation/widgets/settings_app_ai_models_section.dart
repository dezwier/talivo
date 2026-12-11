import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/profile/data/ai_models_service.dart';
import 'package:archipelago/src/features/profile/domain/ai_models.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

typedef SettingsAiModelsLoader = Future<AiModels> Function();
typedef SettingsAiModelsSaver = Future<AiModels> Function({
  String? textModel,
  String? imageModel,
  int? userId,
});

/// Settings → App: which model's text and images to show ("Newest" or a model; older
/// versions fill in). A kind with a single model has nothing to pick and is hidden.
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
          _ModelPickerRow(
            pickerKey: 'settings-ai-text-model',
            label: l10n.settingsTextModelLabel,
            description: l10n.settingsTextModelDescription,
            newestLabel: l10n.settingsModelNewest,
            choice: models.text,
            saving: _savingKind == 'text',
            enabled: _savingKind == null,
            onSelected: (model) => _select('text', model),
          ),
        if (models.image.options.length > 1)
          _ModelPickerRow(
            pickerKey: 'settings-ai-image-model',
            label: l10n.settingsImageModelLabel,
            description: l10n.settingsImageModelDescription,
            newestLabel: l10n.settingsModelNewest,
            choice: models.image,
            saving: _savingKind == 'image',
            enabled: _savingKind == null,
            onSelected: (model) => _select('image', model),
          ),
      ],
    );
  }
}

class _ModelPickerRow extends StatelessWidget {
  const _ModelPickerRow({
    required this.pickerKey,
    required this.label,
    required this.description,
    required this.newestLabel,
    required this.choice,
    required this.saving,
    required this.enabled,
    required this.onSelected,
  });

  final String pickerKey;
  final String label;
  final String description;
  final String newestLabel;
  final AiModelChoice choice;
  final bool saving;
  final bool enabled;
  final ValueChanged<String> onSelected;

  String _display(String value) =>
      value == AiModelChoice.newest ? newestLabel : value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: BorderSide(
        color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
      ),
    );
    final values = [AiModelChoice.newest, ...choice.options];
    final selected =
        values.contains(choice.selected) ? choice.selected : AiModelChoice.newest;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 160,
            child: DecoratedBox(
              decoration: ShapeDecoration(shape: outlineBorder),
              child: SizedBox(
                height: 48,
                child: PopupMenuButton<String>(
                  key: ValueKey<String>(pickerKey),
                  enabled: enabled,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 220),
                  offset: const Offset(0, 40),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  onSelected: onSelected,
                  itemBuilder: (context) => [
                    for (final value in values)
                      PopupMenuItem<String>(
                        value: value,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _display(value),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: value == selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (value == selected)
                              Icon(Icons.check_rounded,
                                  size: 18, color: scheme.primary),
                          ],
                        ),
                      ),
                  ],
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _display(selected),
                            style: theme.textTheme.bodyMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (saving)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        else
                          Icon(
                            Icons.arrow_drop_down,
                            color: enabled
                                ? IconTheme.of(context).color
                                : theme.disabledColor,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
