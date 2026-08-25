import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/data/platform_limits_service.dart';
import 'package:archipelago/src/features/shared/data/topic_service.dart'
    show TopicService, topicIconAlreadyUsed, duplicateTopicIconErrorMessage;
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';

/// Drawer (bottom sheet) for creating a new topic. Controllers are owned by
/// this State and disposed in [dispose], avoiding "used after disposed" errors.
class CreateTopicDrawer extends StatefulWidget {
  final ScrollController? scrollController;
  final VoidCallback? onTopicCreated;
  final VoidCallback? onTopicsChanged;
  /// When false, quota is fetched and at-limit message + premium button shown when applicable.
  final bool isSubscriber;
  final VoidCallback? onOpenPremiumDrawer;
  final String? titleOverride;
  final bool showCommunityDecksSection;

  const CreateTopicDrawer({
    super.key,
    this.scrollController,
    this.onTopicCreated,
    this.onTopicsChanged,
    this.isSubscriber = true,
    this.onOpenPremiumDrawer,
    this.titleOverride,
    this.showCommunityDecksSection = false,
  });

  @override
  State<CreateTopicDrawer> createState() => _CreateTopicDrawerState();
}

class _CreateTopicDrawerState extends State<CreateTopicDrawer> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _iconController = TextEditingController();
  String? _visibility = 'private';
  bool _isCreating = false;

  InputDecoration _buildCreateStyleDecoration({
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

  bool _quotaLoading = true;
  int _ownedCount = 0;
  int? _limit;
  bool get _atLimit =>
      !widget.isSubscriber &&
      _limit != null &&
      _ownedCount >= _limit!;

  @override
  void initState() {
    super.initState();
    if (!widget.isSubscriber) {
      _loadQuota();
    } else {
      _quotaLoading = false;
    }
  }

  Future<void> _loadQuota() async {
    final result = await TopicService.getTopicIslandsQuota();
    final platformLimits = await PlatformLimitsService.getLimits();
    if (!mounted) return;
    setState(() {
      _quotaLoading = false;
      if (result['success'] == true) {
        final data = result['data'] as Map<String, dynamic>?;
        _ownedCount = data?['owned_count'] as int? ?? 0;
        _limit = data?['limit'] as int? ??
            platformLimits?.free.topicIslandsLimit;
      }
    });
  }

  int get _topicLimitForMessage => _limit ?? 5;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _iconController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    final isOnline = Provider.of<ConnectivityProvider>(context, listen: false)
        .isOnline;
    if (!isOnline) {
      AppSnackbar.showError(context, l10n.offlineReconnectToContinue);
      return;
    }
    if (_atLimit) {
      AppSnackbar.showError(
        context,
        l10n.createTopicIslandsLimitReached(_topicLimitForMessage),
      );
      return;
    }
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final topicsProvider = Provider.of<TopicsProvider>(context, listen: false);
    final userId = authProvider.currentUser?.id;
    if (userId == null) return;

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      AppSnackbar.showError(context, l10n.commonPleaseEnterTitle);
      return;
    }
    final iconTrimmed = _iconController.text.trim();
    final ownTopics = topicsProvider.topics
        .where((t) => t.createdByUserId == userId)
        .toList();
    if (iconTrimmed.isNotEmpty &&
        topicIconAlreadyUsed(ownTopics, iconTrimmed)) {
      AppSnackbar.showError(
          context, duplicateTopicIconErrorMessage(iconTrimmed));
      return;
    }

    setState(() => _isCreating = true);
    FocusScope.of(context).unfocus(); // Dismiss keyboard so the drawer goes down

    final result = await TopicService.createTopic(
      title,
      userId: userId,
      description: _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text.trim()
          : null,
      icon: iconTrimmed.isNotEmpty ? iconTrimmed : null,
      visibility: _visibility,
    );

    if (!mounted) return;
    setState(() => _isCreating = false);

    if (result['success'] == true) {
      await topicsProvider.refresh();
      widget.onTopicCreated?.call();
      if (!mounted) return;
      Navigator.of(context).pop();
      AppSnackbar.showSuccess(context, l10n.topicsTopicCreatedSuccess);
    } else {
      final errorMessage =
          result['error'] as String? ?? l10n.topicsTopicCreateFailed;
      AppSnackbar.showError(context, errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final l10n = AppLocalizations.of(context)!;
    final sectionSubtitleStyle =
        Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.78),
            );
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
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
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
            child: Row(
              children: [
                Text(
                  widget.titleOverride ?? l10n.createCreateTopicIslandTitle,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: _isCreating ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
          ),
          Flexible(
            child: SingleChildScrollView(
              controller: widget.scrollController,
              padding: const EdgeInsets.fromLTRB(16.0, 22.0, 16.0, 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showCommunityDecksSection) ...[
                    Text(
                      l10n.createAddOwnTopicDeckSubtitle,
                      style: sectionSubtitleStyle,
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _iconController,
                          builder: (context, value, _) {
                            const maxIcon = 1;
                            return TextField(
                              controller: _iconController,
                              enabled: !_isCreating,
                              maxLength: maxIcon,
                              decoration: _buildCreateStyleDecoration(
                                labelText:
                                    AppLocalizations.of(context)!.topicsTopicIconLabel,
                                hintText:
                                    AppLocalizations.of(context)!.topicsTopicIconHint,
                                counterText: '',
                              ),
                              textCapitalization: TextCapitalization.sentences,
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 7,
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _titleController,
                          builder: (context, value, _) {
                            const maxTitle = 100;
                            final len = value.text.length;
                            return TextField(
                              controller: _titleController,
                              enabled: !_isCreating,
                              maxLength: maxTitle,
                              decoration: _buildCreateStyleDecoration(
                                labelText:
                                    AppLocalizations.of(context)!.topicsTopicTitleLabel,
                                hintText:
                                    AppLocalizations.of(context)!.topicsTopicTitleHint,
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
                    valueListenable: _descriptionController,
                    builder: (context, value, _) {
                      const maxDescription = 300;
                      final len = value.text.length;
                      return TextField(
                        controller: _descriptionController,
                        enabled: !_isCreating,
                        maxLength: maxDescription,
                        decoration: _buildCreateStyleDecoration(
                          labelText: AppLocalizations.of(context)!
                              .topicsTopicDescriptionLabel,
                          hintText: AppLocalizations.of(context)!
                              .topicsTopicDescriptionHint,
                          counterText: len >= maxDescription ? '$len / $maxDescription' : '',
                        ),
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: 1,
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Builder(
                    builder: (context) {
                      final isAdmin = Provider.of<AuthProvider>(context, listen: false).currentUser?.isAdmin ?? false;
                      if (!isAdmin) return const SizedBox.shrink();
                      return DropdownButtonFormField<String>(
                        key: ValueKey(_visibility),
                        initialValue: _visibility,
                        decoration: _buildCreateStyleDecoration(
                          labelText:
                              AppLocalizations.of(context)!.dictionaryVisibilityLabel,
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'private',
                            child: Text(AppLocalizations.of(context)!.topicsPrivateLabel),
                          ),
                          DropdownMenuItem(
                            value: 'public',
                            child: Text(AppLocalizations.of(context)!.topicsPublicLabel),
                          ),
                        ],
                        onChanged: _isCreating
                            ? null
                            : (value) {
                                setState(() => _visibility = value);
                              },
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      TextButton(
                        onPressed: _isCreating
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: Text(AppLocalizations.of(context)!.commonCancelButton),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: (_isCreating || _atLimit || !isOnline)
                            ? null
                            : _submit,
                        child: _isCreating
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.white),
                                ),
                              )
                            : Text(AppLocalizations.of(context)!.createCreateButton),
                      ),
                    ],
                  ),
                  if (!isOnline) ...[
                    const SizedBox(height: 12),
                    Text(
                      AppLocalizations.of(context)!.offlineReconnectToContinue,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                  if (!widget.isSubscriber && !_quotaLoading && _atLimit) ...[
                    const SizedBox(height: 34),
                    Text(
                      AppLocalizations.of(context)!
                          .createTopicIslandsLimitReached(_topicLimitForMessage),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                  if (!widget.isSubscriber &&
                      !_quotaLoading &&
                      _atLimit &&
                      widget.onOpenPremiumDrawer != null) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => widget.onOpenPremiumDrawer?.call(),
                        icon: const Icon(Icons.workspace_premium, size: 20),
                        label: Text(
                          AppLocalizations.of(context)!.premiumCta,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: AppTypography.scaleFontSize(16),
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (widget.showCommunityDecksSection) ...[
                    const SizedBox(height: 22),
                    Divider(
                      height: 10,
                      thickness: 1,
                      color: Theme.of(context)
                          .colorScheme
                          .outline
                          .withValues(alpha: 0.2),
                    ),
                    const SizedBox(height: 22),
                    Text(
                      l10n.createAddCommunityDeckSubtitle,
                      style: sectionSubtitleStyle,
                    ),
                    const SizedBox(height: 10),
                    CommunityDecksCardSection(
                      onTopicUpdated: (_) => widget.onTopicsChanged?.call(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the create-topic drawer as a modal bottom sheet (same pattern as
/// [showTopicDrawer]). Optional [onTopicCreated] is called after a topic
/// is created and the topics list has been refreshed.
/// [isSubscriber] and [onOpenPremiumDrawer] control free-user limit message and premium CTA.
void showCreateTopicDrawer(
  BuildContext context, {
  VoidCallback? onTopicCreated,
  VoidCallback? onTopicsChanged,
  bool isSubscriber = true,
  VoidCallback? onOpenPremiumDrawer,
  String? titleOverride,
  bool showCommunityDecksSection = false,
}) {
  final authProvider = Provider.of<AuthProvider>(context, listen: false);
  final isOnline =
      Provider.of<ConnectivityProvider>(context, listen: false).isOnline;
  if (!isOnline) {
    AppSnackbar.showError(
      context,
      AppLocalizations.of(context)!.offlineReconnectToContinue,
    );
    return;
  }
  final userId = authProvider.currentUser?.id;
  if (userId == null) {
    AppSnackbar.showError(context, AppLocalizations.of(context)!.topicsPleaseLogInToCreateTopics);
    return;
  }

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) {
      final bottomInset = MediaQuery.of(context).viewInsets.bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: DraggableSheetWrapper(
          initialChildSize: 0.9,
          minChildSize: 0.25,
          maxChildSize: 0.9,
          childBuilder: (scrollController) => CreateTopicDrawer(
            scrollController: scrollController,
            onTopicCreated: onTopicCreated,
            onTopicsChanged: onTopicsChanged,
            isSubscriber: isSubscriber,
            onOpenPremiumDrawer: onOpenPremiumDrawer,
            titleOverride: titleOverride,
            showCommunityDecksSection: showCommunityDecksSection,
          ),
        ),
      );
    },
  );
}
