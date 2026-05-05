import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/constants/app_colors.dart';

/// Edit topic island bottom sheet: title, icon, description, visibility, delete/cancel/save.
/// Controllers and loading state are owned by the caller; this widget only renders and invokes callbacks.
class TopicEditSheet extends StatelessWidget {
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController iconController;
  final String? initialVisibility;
  final ValueNotifier<String?> visibilityNotifier;
  final bool isUpdating;
  final bool isDeleting;
  final void Function(BuildContext sheetContext, String? newVisibility) onSave;
  final void Function(BuildContext sheetContext) onDelete;
  final VoidCallback onClose;
  final bool canEditTopic;
  final bool canShareTopic;
  final Widget? shareSection;
  final bool canUnsubscribeTopic;
  final bool isUnsubscribing;
  final Future<void> Function()? onUnsubscribe;
  final String? topicTypeLabel;
  final Widget? topicTypeLeading;
  final String? topicName;
  final String? topicIcon;

  /// When false, visibility row is hidden and topic is always saved as private (e.g. non-admin).
  final bool canSetPublic;

  const TopicEditSheet({
    super.key,
    required this.titleController,
    required this.descriptionController,
    required this.iconController,
    required this.initialVisibility,
    required this.visibilityNotifier,
    required this.isUpdating,
    required this.isDeleting,
    required this.onSave,
    required this.onDelete,
    required this.onClose,
    this.canSetPublic = true,
    this.canEditTopic = true,
    this.canShareTopic = false,
    this.shareSection,
    this.canUnsubscribeTopic = false,
    this.isUnsubscribing = false,
    this.onUnsubscribe,
    this.topicTypeLabel,
    this.topicTypeLeading,
    this.topicName,
    this.topicIcon,
  });

  InputDecoration _buildCreateStyleDecoration(
    BuildContext context, {
    required String labelText,
    String? hintText,
    String? counterText,
  }) {
    final outlineColor = Theme.of(context).brightness == Brightness.light
        ? Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)
        : Theme.of(context).colorScheme.outline.withValues(alpha: 0.5);

    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      counterText: counterText,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outlineColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outlineColor),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: outlineColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.primary,
          width: 2,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: Theme.of(context).colorScheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(
          color: Theme.of(context).colorScheme.error,
          width: 2,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.9,
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkBackground
              : AppColors.lightBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Text(
                    'Topic Deck Settings',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Divider(
                height: 1,
                thickness: 1,
                color:
                    Theme.of(context).colorScheme.outline.withValues(alpha: 0.25),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (topicTypeLabel != null && topicTypeLabel!.trim().isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      topicIcon?.isNotEmpty == true ? topicIcon! : '📚',
                                      style: const TextStyle(fontSize: 15),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        topicName ?? '',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(fontWeight: FontWeight.w600),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (topicTypeLeading != null) ...[
                                      const SizedBox(width: 6),
                                      topicTypeLeading!,
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        topicTypeLabel!,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                                  .withValues(alpha: 0.72),
                                            ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Divider(
                        height: 20,
                        thickness: 1,
                        color: Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.25),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (canEditTopic) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 1,
                            child: ValueListenableBuilder<TextEditingValue>(
                              valueListenable: iconController,
                              builder: (context, value, _) {
                                const maxIcon = 1;
                                return TextField(
                                  controller: iconController,
                                  onTapOutside: (_) =>
                                      FocusScope.of(context).unfocus(),
                                  textInputAction: TextInputAction.done,
                                  maxLength: maxIcon,
                                  decoration: _buildCreateStyleDecoration(
                                    context,
                                    labelText: AppLocalizations.of(context)!
                                        .topicsTopicIconLabel,
                                    hintText: AppLocalizations.of(context)!
                                        .topicsTopicIconHint,
                                    counterText: '',
                                  ),
                                  textCapitalization: TextCapitalization.sentences,
                                );
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 3,
                            child: ValueListenableBuilder<TextEditingValue>(
                              valueListenable: titleController,
                              builder: (context, value, _) {
                                const maxTitle = 100;
                                final len = value.text.length;
                                return TextField(
                                  controller: titleController,
                                  onTapOutside: (_) =>
                                      FocusScope.of(context).unfocus(),
                                  textInputAction: TextInputAction.done,
                                  maxLength: maxTitle,
                                  decoration: _buildCreateStyleDecoration(
                                    context,
                                    labelText: AppLocalizations.of(context)!
                                        .topicsTopicTitleLabel,
                                    hintText: AppLocalizations.of(context)!
                                        .topicsTopicTitleHint,
                                    counterText:
                                        len >= maxTitle ? '$len / $maxTitle' : '',
                                  ),
                                  textCapitalization: TextCapitalization.sentences,
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: descriptionController,
                        builder: (context, value, _) {
                          const maxDescription = 300;
                          final len = value.text.length;
                          return TextField(
                            controller: descriptionController,
                            onTapOutside: (_) =>
                                FocusScope.of(context).unfocus(),
                            textInputAction: TextInputAction.done,
                            maxLength: maxDescription,
                            decoration: _buildCreateStyleDecoration(
                              context,
                              labelText: AppLocalizations.of(context)!
                                  .topicsTopicDescriptionLabel,
                              hintText: AppLocalizations.of(context)!
                                  .topicsTopicDescriptionHint,
                              counterText: len >= maxDescription
                                  ? '$len / $maxDescription'
                                  : '',
                            ),
                            textCapitalization: TextCapitalization.sentences,
                            minLines: 2,
                            maxLines: 4,
                          );
                        },
                      ),
                      const SizedBox(height: 12),
                      if (canSetPublic) ...[
                        ValueListenableBuilder<String?>(
                          valueListenable: visibilityNotifier,
                          builder: (context, visibilityValue, _) {
                            final v = (visibilityValue ?? initialVisibility) ??
                                'private';
                            return DropdownButtonFormField<String>(
                              key: const ValueKey('topic_edit_visibility'),
                              value: v,
                              decoration: _buildCreateStyleDecoration(
                                context,
                                labelText: AppLocalizations.of(context)!
                                    .dictionaryVisibilityLabel,
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: 'private',
                                  child: Text(AppLocalizations.of(context)!
                                      .topicsPrivateLabel),
                                ),
                                DropdownMenuItem(
                                  value: 'public',
                                  child: Text(AppLocalizations.of(context)!
                                      .topicsPublicLabel),
                                ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;
                                visibilityNotifier.value = value;
                              },
                            );
                          },
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: (isUpdating || isDeleting)
                                ? null
                                : () => onDelete(context),
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  Theme.of(context).colorScheme.error,
                            ),
                            child: isDeleting
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(AppLocalizations.of(context)!
                                    .topicsDeleteTopicButton),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: (isUpdating || isDeleting)
                                    ? null
                                    : onClose,
                                child: Text(AppLocalizations.of(context)!
                                    .commonCancelButton),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton(
                                onPressed: (isUpdating || isDeleting)
                                    ? null
                                    : () => onSave(
                                        context,
                                        canSetPublic
                                            ? visibilityNotifier.value
                                            : 'private'),
                                child: isUpdating
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                  Colors.white),
                                        ),
                                      )
                                    : Text(AppLocalizations.of(context)!
                                        .commonSaveButton),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                    if (canEditTopic && canShareTopic && shareSection != null) ...[
                      const SizedBox(height: 20),
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: Theme.of(context)
                            .colorScheme
                            .outline
                            .withValues(alpha: 0.25),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (canShareTopic && shareSection != null) ...[
                      shareSection!,
                      const SizedBox(height: 12),
                    ],
                    if (canUnsubscribeTopic) ...[
                      if (canEditTopic || (canShareTopic && shareSection != null)) ...[
                        const SizedBox(height: 16),
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: Theme.of(context)
                              .colorScheme
                              .outline
                              .withValues(alpha: 0.25),
                        ),
                        const SizedBox(height: 26),
                      ],
                      Text(
                        AppLocalizations.of(context)!.topicsRemoveTopicIslandConfirmTitle,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: isUnsubscribing ? null : onUnsubscribe,
                          icon: isUnsubscribing
                              ? const SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.remove_circle_outline),
                          label: Text(
                            AppLocalizations.of(context)!
                                .topicsRemoveFromCardsConfirmButton,
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
