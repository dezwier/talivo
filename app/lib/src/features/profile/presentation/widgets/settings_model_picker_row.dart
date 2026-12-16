import 'package:flutter/material.dart';
import 'package:lfd_settings/lfd_settings.dart';

/// One entry of a model picker: the value saved, the model's name, and
/// whether it is the newest model (shown as "name (newest)").
class SettingsModelOption {
  const SettingsModelOption({
    required this.value,
    required this.name,
    this.newest = false,
  });

  final String value;
  final String name;
  final bool newest;
}

/// Settings → App: a model row (course, card or image) with a dropdown of
/// [options]. The newest model reads "gpt-6.1-terra (newest)".
class SettingsModelPickerRow extends StatelessWidget {
  const SettingsModelPickerRow({
    super.key,
    required this.pickerKey,
    required this.label,
    required this.description,
    required this.newestLabel,
    required this.options,
    required this.selected,
    required this.saving,
    required this.enabled,
    required this.onSelected,
  });

  final String pickerKey;
  final String label;
  final String description;

  /// The word for "newest", shown in brackets after the model's name.
  final String newestLabel;
  final List<SettingsModelOption> options;

  /// The [SettingsModelOption.value] that is selected.
  final String selected;
  final bool saving;
  final bool enabled;
  final ValueChanged<String> onSelected;

  /// In the menu: "gpt-6.1-terra (newest)" on one line.
  Widget _menuText(BuildContext context, SettingsModelOption option,
      {required bool bold}) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
    );
    return Row(
      children: [
        Flexible(
          child: Text(option.name, style: style, overflow: TextOverflow.ellipsis),
        ),
        if (option.newest)
          Text(' ($newestLabel)', style: style?.copyWith(color: _muted(theme))),
      ],
    );
  }

  /// In the closed dropdown, which is narrow: "(newest)" small under the name.
  Widget _faceText(BuildContext context, SettingsModelOption option) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          option.name,
          style: theme.textTheme.bodyMedium,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (option.newest)
          Text(
            '($newestLabel)',
            style: theme.textTheme.labelSmall?.copyWith(color: _muted(theme)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }

  static Color _muted(ThemeData theme) =>
      theme.colorScheme.onSurface.withValues(alpha: 0.6);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = options.firstWhere(
      (o) => o.value == selected,
      orElse: () => options.first,
    );

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: SettingsFormStyles.settingsRow(
        context: context,
        label: label,
        description: description,
        control: DecoratedBox(
          decoration: ShapeDecoration(
            shape: SettingsFormStyles.outlineBorder(context),
          ),
          child: SizedBox(
            height: 48,
            child: PopupMenuButton<String>(
              key: ValueKey<String>(pickerKey),
              enabled: enabled,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 260),
              offset: const Offset(0, 40),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              onSelected: onSelected,
              itemBuilder: (context) => [
                for (final option in options)
                  PopupMenuItem<String>(
                    value: option.value,
                    child: Row(
                      children: [
                        Expanded(
                          child: _menuText(
                            context,
                            option,
                            bold: option.value == current.value,
                          ),
                        ),
                        if (option.value == current.value)
                          Icon(Icons.check_rounded,
                              size: 18, color: scheme.primary),
                      ],
                    ),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Expanded(child: _faceText(context, current)),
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
    );
  }
}
