import 'dart:async';

import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

typedef SettingsCourseModelsLoader = Future<GrammarCatalogList> Function({
  required String learningLanguageCode,
  required String nativeLanguageCode,
});

typedef SettingsCourseModelSelector = Future<void> Function({String? model});

/// Course catalog model picker for Settings → App, under learning language.
///
/// Hidden when fewer than two models are available for the current pair.
class SettingsAppCourseModelSection extends StatefulWidget {
  const SettingsAppCourseModelSection({
    super.key,
    required this.nativeLanguageCode,
    required this.learningLanguageCode,
    this.loadCatalog,
    this.selectModel,
  });

  final String? nativeLanguageCode;
  final String? learningLanguageCode;
  final SettingsCourseModelsLoader? loadCatalog;
  final SettingsCourseModelSelector? selectModel;

  @override
  State<SettingsAppCourseModelSection> createState() =>
      _SettingsAppCourseModelSectionState();
}

class _SettingsAppCourseModelSectionState
    extends State<SettingsAppCourseModelSection> {
  List<String> _models = const [];
  String? _selected;
  bool _loading = false;
  bool _saving = false;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadModels());
  }

  @override
  void didUpdateWidget(covariant SettingsAppCourseModelSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nativeLanguageCode != widget.nativeLanguageCode ||
        oldWidget.learningLanguageCode != widget.learningLanguageCode) {
      unawaited(_loadModels());
    }
  }

  Future<void> _loadModels() async {
    final learning = widget.learningLanguageCode?.trim();
    final native = widget.nativeLanguageCode?.trim();
    final seq = ++_loadSeq;
    if (learning == null ||
        learning.isEmpty ||
        native == null ||
        native.isEmpty) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _models = const [];
        _selected = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final loader = widget.loadCatalog ?? GrammarCatalogService.getCatalog;
      final catalog = await loader(
        learningLanguageCode: learning,
        nativeLanguageCode: native,
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _models = catalog.catalogModels;
        _selected = catalog.catalogModel;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _models = const [];
        _selected = null;
        _loading = false;
      });
    }
  }

  Future<void> _onSelect(String? model) async {
    if (model == null || model == _selected || _saving) return;
    setState(() => _saving = true);
    try {
      final select = widget.selectModel ?? GrammarCatalogService.onboardCatalog;
      await select(model: model);
      if (!mounted) return;
      setState(() {
        _selected = model;
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackbar.showNeutralAt(
        context,
        message: e.toString(),
        preferBelow: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_models.length <= 1) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final borderSide = BorderSide(
      color: scheme.outline.withValues(alpha: isLight ? 0.3 : 0.5),
    );
    final outlineBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: borderSide,
    );
    final l10n = AppLocalizations.of(context)!;
    final finePrintStyle = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurface.withValues(alpha: 0.7),
    );
    final selected = _selected != null && _models.contains(_selected)
        ? _selected!
        : _models.first;
    final enabled = !_loading && !_saving;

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
                  l10n.settingsCourseModelLabel,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  l10n.settingsCourseModelDescription,
                  style: finePrintStyle,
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
                  key: const ValueKey<String>('settings-course-model'),
                  enabled: enabled,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 220),
                  offset: const Offset(0, 40),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  onSelected: _onSelect,
                  itemBuilder: (context) => [
                    for (final model in _models)
                      PopupMenuItem<String>(
                        value: model,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                model,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: model == selected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (model == selected)
                              Icon(
                                Icons.check_rounded,
                                size: 18,
                                color: scheme.primary,
                              ),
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
                            selected,
                            style: theme.textTheme.bodyMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (_saving || _loading)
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
