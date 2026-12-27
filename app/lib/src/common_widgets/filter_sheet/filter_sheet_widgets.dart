import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/constants/app_typography.dart';

/// Shared chip, row, and label widgets for [FilterSheet].
class FilterSheetSectionTitle extends StatelessWidget {
  const FilterSheetSectionTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.68),
            fontWeight: FontWeight.w600,
          ),
    );
  }
}

class FilterSheetVerticalTitle extends StatelessWidget {
  const FilterSheetVerticalTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return RotatedBox(
      quarterTurns: -1,
      child: Text(
        title,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.6),
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
            ),
      ),
    );
  }
}

class FilterSheetAllOnButton extends StatelessWidget {
  const FilterSheetAllOnButton({
    super.key,
    required this.allSelected,
    required this.onPressed,
    this.isEnabled = true,
  });

  final bool allSelected;
  final VoidCallback? onPressed;
  final bool isEnabled;

  @override
  Widget build(BuildContext context) {
    final isDisabled = !isEnabled || onPressed == null;

    return GestureDetector(
      onTap: isDisabled ? null : onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0),
            width: 1,
            style: BorderStyle.solid,
          ),
        ),
        child: Text(
          allSelected
              ? AppLocalizations.of(context)!.filterAllOff
              : AppLocalizations.of(context)!.filterAllOn,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: isDisabled
                    ? Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.3)
                    : Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.5),
                fontSize: AppTypography.scaleFontSize(12),
              ),
        ),
      ),
    );
  }
}

class FilterSheetChip extends StatelessWidget {
  const FilterSheetChip({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.isEnabled = true,
    this.icon,
    this.minWidth,
  });

  final String label;
  final bool isSelected;
  final VoidCallback? onTap;
  final bool isEnabled;
  final String? icon;
  final double? minWidth;

  @override
  Widget build(BuildContext context) {
    final isDisabled = !isEnabled || onTap == null;

    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      child: Container(
        constraints:
            minWidth != null ? BoxConstraints(minWidth: minWidth!) : null,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        decoration: BoxDecoration(
          color: isDisabled
              ? Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5)
              : isSelected
                  ? Theme.of(context).colorScheme.primaryContainer
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDisabled
                ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.1)
                : isSelected
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context)
                        .colorScheme
                        .outline
                        .withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: icon != null && icon!.isNotEmpty
            ? Text(
                icon!,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.2,
                  color: isDisabled
                      ? Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.3)
                      : isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  color: isDisabled
                      ? Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.3)
                      : isSelected
                          ? Theme.of(context).colorScheme.onPrimaryContainer
                          : Theme.of(context).colorScheme.onSurface,
                ),
              ),
      ),
    );
  }
}

class FilterSheetTopicRow extends StatelessWidget {
  const FilterSheetTopicRow({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    this.count,
    required this.isSelected,
    required this.onTap,
    this.onLongPress,
    this.trailingActions,
  });

  final String icon;
  final String title;
  final String? description;
  final int? count;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget? trailingActions;

  static const double _iconSlotSize = 24;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
          // Centred, also with a description: the checkbox and the button share one middle.
          child: Row(
            children: [
              SizedBox(
                width: _iconSlotSize,
                height: _iconSlotSize,
                child: Center(
                  child: Text(
                    icon,
                    style: const TextStyle(fontSize: 25, height: 1),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (count != null && count! > 0) ...[
                          const SizedBox(width: 6),
                          Text(
                            count.toString(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (description != null && description!.trim().isNotEmpty)
                      Text(
                        description!.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.7),
                        ),
                      ),
                  ],
                ),
              ),
              Theme(
                data: Theme.of(context).copyWith(
                  checkboxTheme: Theme.of(context).checkboxTheme.copyWith(
                        visualDensity:
                            const VisualDensity(horizontal: -4, vertical: -4),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                ),
                child: Checkbox(
                  value: isSelected,
                  onChanged: (_) => onTap(),
                  activeColor: theme.colorScheme.primary.withValues(
                    alpha: theme.brightness == Brightness.light ? 0.85 : 1,
                  ),
                  side: BorderSide(
                    color: theme.colorScheme.onSurface.withValues(
                      alpha: theme.brightness == Brightness.light ? 0.35 : 0.6,
                    ),
                    width: 1.1,
                  ),
                ),
              ),
              // Every row keeps the button's place, so the checkboxes stay in one column.
              const SizedBox(width: 10),
              trailingActions ??
                  const SizedBox(width: FilterSheetOpenTopicButton.size),
            ],
          ),
        ),
      ),
    );
  }
}

/// The button at the end of a topic row: a tinted rounded square with a
/// chevron that opens the deck's drawer, so it reads as a button and not a
/// caret; a level's row shows its packs with the same button and [icon].
class FilterSheetOpenTopicButton extends StatelessWidget {
  const FilterSheetOpenTopicButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    this.icon = Icons.chevron_right_rounded,
  });

  final String tooltip;
  final VoidCallback onTap;
  final IconData icon;

  /// Width and height of the button.
  static const double size = 34;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: scheme.primary.withValues(alpha: isLight ? 0.10 : 0.18),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: 24, color: scheme.primary),
          ),
        ),
      ),
    );
  }
}

class FilterSheetCreateTopicRow extends StatelessWidget {
  const FilterSheetCreateTopicRow({
    super.key,
    required this.onTap,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 14.0),
          child: Row(
            children: [
              Icon(
                Icons.add,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Add Topic Deck',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A filter sheet's search field: what is typed narrows the cards; the cross clears it.
class FilterSheetSearchField extends StatefulWidget {
  const FilterSheetSearchField({super.key, required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<FilterSheetSearchField> createState() => _FilterSheetSearchFieldState();
}

class _FilterSheetSearchFieldState extends State<FilterSheetSearchField> {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final iconColor = scheme.onSurface.withValues(alpha: 0.6);
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: widget.controller,
        textCapitalization: TextCapitalization.sentences,
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        onChanged: (value) {
          widget.onChanged(value);
          setState(() {});
        },
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context)!.filterSearchHint,
          prefixIcon: Icon(Icons.search, color: iconColor),
          suffixIcon: widget.controller.text.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear, color: iconColor),
                  onPressed: () {
                    widget.controller.clear();
                    widget.onChanged('');
                    setState(() {});
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
    );
  }
}
