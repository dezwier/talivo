import 'package:flutter/material.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_header_action_button.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class CourseCatalogVersionsButton extends StatefulWidget {
  const CourseCatalogVersionsButton({
    super.key,
    required this.models,
    this.selectedModel,
    required this.onSelectModel,
  });

  final List<String> models;
  final String? selectedModel;
  final ValueChanged<String> onSelectModel;

  @override
  State<CourseCatalogVersionsButton> createState() =>
      _CourseCatalogVersionsButtonState();
}

class _CourseCatalogVersionsButtonState
    extends State<CourseCatalogVersionsButton> {
  final GlobalKey _buttonKey = GlobalKey();
  OverlayEntry? _entry;
  bool _open = false;

  @override
  void didUpdateWidget(CourseCatalogVersionsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_open) {
      _entry?.markNeedsBuild();
    }
  }

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry = null;
    _open = false;
  }

  void _toggle() {
    if (_open) {
      setState(_removeOverlay);
      return;
    }
    final buttonBox =
        _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (buttonBox == null || !buttonBox.hasSize) return;
    final overlay = Overlay.of(context);
    final overlayBox = overlay.context.findRenderObject() as RenderBox?;
    if (overlayBox == null) return;
    final origin = buttonBox.localToGlobal(Offset.zero, ancestor: overlayBox);
    final top = origin.dy + buttonBox.size.height + 6;
    _entry = insertCourseListOverlay(
      context: context,
      top: top,
      onDismiss: () => setState(_removeOverlay),
      child: CourseCatalogVersionList(
        models: widget.models,
        selectedModel: widget.selectedModel,
        onSelect: (model) {
          setState(_removeOverlay);
          widget.onSelectModel(model);
        },
      ),
    );
    setState(() => _open = true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return CourseHeaderActionButton(
      key: _buttonKey,
      icon: Icons.layers_rounded,
      tooltip: l10n.courseCatalogVersionsLabel,
      onPressed: _toggle,
    );
  }
}

class CourseCatalogVersionList extends StatelessWidget {
  const CourseCatalogVersionList({
    super.key,
    required this.models,
    this.selectedModel,
    required this.onSelect,
  });

  final List<String> models;
  final String? selectedModel;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      shrinkWrap: true,
      children: [
        for (final model in models)
          Material(
            color: model == selectedModel
                ? colorScheme.primaryContainer.withValues(alpha: 0.14)
                : colorScheme.surface,
            child: InkWell(
              onTap: () => onSelect(model),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        model,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: model == selectedModel
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                    if (model == selectedModel)
                      Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
