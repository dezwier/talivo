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
  /// When false, only "Private" is shown and user cannot set visibility to public (e.g. non-admin).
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
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkBackground
              : AppColors.lightBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: ValueListenableBuilder<String?>(
          valueListenable: visibilityNotifier,
          builder: (_, visibilityValue, __) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      Text(
                        AppLocalizations.of(context)!.topicsEditTopicIslandTitle,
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
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: titleController,
                          builder: (context, value, _) {
                            const maxTitle = 100;
                            final len = value.text.length;
                            return TextField(
                              controller: titleController,
                              textInputAction: TextInputAction.done,
                              maxLength: maxTitle,
                              decoration: InputDecoration(
                                labelText: AppLocalizations.of(context)!.topicsTopicTitleLabel,
                                hintText: AppLocalizations.of(context)!.topicsTopicTitleHint,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
                                counterText: len >= maxTitle ? '$len / $maxTitle' : '',
                              ),
                              textCapitalization: TextCapitalization.sentences,
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: iconController,
                          builder: (context, value, _) {
                            const maxIcon = 1;
                            final len = value.text.length;
                            return TextField(
                              controller: iconController,
                              textInputAction: TextInputAction.done,
                              maxLength: maxIcon,
                              decoration: InputDecoration(
                                labelText: AppLocalizations.of(context)!.topicsTopicIconLabel,
                                hintText: AppLocalizations.of(context)!.topicsTopicIconHint,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
                                counterText: len >= maxIcon ? '$len / $maxIcon' : '',
                              ),
                              textCapitalization: TextCapitalization.sentences,
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: descriptionController,
                          builder: (context, value, _) {
                            const maxDescription = 300;
                            final len = value.text.length;
                            return TextField(
                              controller: descriptionController,
                              textInputAction: TextInputAction.done,
                              maxLength: maxDescription,
                              decoration: InputDecoration(
                                labelText: AppLocalizations.of(context)!.topicsTopicDescriptionLabel,
                                hintText: AppLocalizations.of(context)!.topicsTopicDescriptionHint,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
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
                        DropdownButtonFormField<String>(
                          value: canSetPublic
                              ? (visibilityValue ?? initialVisibility)
                              : 'private',
                          decoration: InputDecoration(
                            labelText: AppLocalizations.of(context)!.dictionaryVisibilityLabel,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'private',
                              child: Text(
                                  AppLocalizations.of(context)!.topicsPrivateLabel),
                            ),
                            if (canSetPublic)
                              DropdownMenuItem(
                                value: 'public',
                                child: Text(
                                    AppLocalizations.of(context)!.topicsPublicLabel),
                              ),
                          ],
                          onChanged: (value) {
                            if (value == null) return;
                            visibilityNotifier.value = value;
                          },
                        ),
                        const SizedBox(height: 24),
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
                                            valueColor: AlwaysStoppedAnimation<
                                                Color>(Colors.white),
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
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
