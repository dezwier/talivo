part of 'filter_sheet.dart';

/// Shared chip, row, and label builders for [FilterSheet].
extension _FilterSheetStateWidgets on _FilterSheetState {
  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.68),
            fontWeight: FontWeight.w600,
          ),
    );
  }

  Widget _buildVerticalTitle(String title) {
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

  Widget _buildAllOnButton({
    required bool allSelected,
    required VoidCallback? onPressed,
    bool isEnabled = true,
  }) {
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

  Widget _buildFilterChip({
    Key? key,
    required String label,
    required bool isSelected,
    required VoidCallback? onTap,
    bool isEnabled = true,
    String? icon,
    double? minWidth,
  }) {
    final isDisabled = !isEnabled || onTap == null;

    return GestureDetector(
      onTap: isDisabled ? null : onTap,
      child: Container(
        key: key,
        constraints:
            minWidth != null ? BoxConstraints(minWidth: minWidth) : null,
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
        child: icon != null && icon.isNotEmpty
            ? Text(
                icon,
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

  static const double _topicFilterIconSlotSize = 24;

  Widget _buildTopicFilterIcon(String icon) {
    return SizedBox(
      width: _topicFilterIconSlotSize,
      height: _topicFilterIconSlotSize,
      child: Center(
        child: Text(
          icon,
          style: const TextStyle(fontSize: 25, height: 1),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _buildTopicFilterRow({
    Key? key,
    required String icon,
    required String title,
    String? description,
    int? count,
    required bool isSelected,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
    Widget? trailingActions,
  }) {
    final theme = Theme.of(context);
    final hasDescription =
        description != null && description.trim().isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
          child: Row(
            crossAxisAlignment:
                hasDescription ? CrossAxisAlignment.start : CrossAxisAlignment.center,
            children: [
              Padding(
                padding: EdgeInsets.only(top: hasDescription ? 2 : 0),
                child: _buildTopicFilterIcon(icon),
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
                        if (count != null && count > 0) ...[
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
                    if (description != null && description.trim().isNotEmpty)
                      Text(
                        description.trim(),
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
              if (trailingActions != null) ...[
                const SizedBox(width: 10),
                trailingActions,
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactActionIcon({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 14,
        containedInkWell: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(3.0, 3.0, 0, 3.0),
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }

  Widget _buildCreateTopicRow({
    required VoidCallback onTap,
  }) {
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
