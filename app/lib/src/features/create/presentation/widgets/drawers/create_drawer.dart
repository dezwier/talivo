import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/constants/app_typography.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/common_widgets/draggable_sheet_wrapper.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_languages_message.dart';

/// State for the create drawer: how many slots are incomplete and whether create is allowed.
class CreateDrawerState {
  final int incompleteCount;
  final bool canCreate;
  final bool isOnline;

  const CreateDrawerState({
    required this.incompleteCount,
    required this.canCreate,
    required this.isOnline,
  });
}

/// Bottom sheet drawer for confirming create (same pattern as topic drawer, leaderboard drawer).
class CreateDrawer extends StatelessWidget {
  final CreateConceptController controller;
  final ValueListenable<CreateDrawerState> drawerState;
  final VoidCallback onCreate;
  final VoidCallback onClose;
  /// When provided (e.g. by [DraggableSheetWrapper]), dragging down when at top dismisses the sheet.
  final ScrollController? scrollController;

  const CreateDrawer({
    super.key,
    required this.controller,
    required this.drawerState,
    required this.onCreate,
    required this.onClose,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : AppColors.lightBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.max,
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
          _buildHeader(context),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          Expanded(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                return ValueListenableBuilder<CreateDrawerState>(
                  valueListenable: drawerState,
                  builder: (context, state, __) {
                    return SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CreateLanguagesMessage(controller: controller),
                          const SizedBox(height: 16),
                          _buildSummary(context),
                          if (state.incompleteCount > 0) ...[
                            const SizedBox(height: 12),
                            _buildIncompleteMessage(context, state.incompleteCount),
                          ],
                          if (!state.isOnline) ...[
                            const SizedBox(height: 12),
                            _buildOfflineMessage(context),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          _buildBottomButton(context),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 12.0, 8.0, 0.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            AppLocalizations.of(context)!.createDrawerTitle,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 24),
            onPressed: onClose,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          ),
        ],
      ),
    );
  }

  Widget _buildSummary(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final n = controller.slotCount;
    final topics = controller.selectedTopics;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
    );
    String text;
    if (topics.isEmpty) {
      text = l10n.createDrawerNoTopics(n.toString());
    } else {
      text = l10n.createDrawerCardsForTopics(n.toString());
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          Icons.style_outlined,
          size: 16,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(text, style: style),
              if (topics.isNotEmpty)
                ...topics.map((Topic t) {
                  final icon = t.icon != null && t.icon!.isNotEmpty ? t.icon! : '📁';
                  return Text(icon, style: TextStyle(fontSize: AppTypography.scaleFontSize(16), height: 1.0));
                }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIncompleteMessage(BuildContext context, int count) {
    final l10n = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.error,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.warning_amber_rounded,
          size: 16,
          color: Theme.of(context).colorScheme.error,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            count == 1
                ? l10n.createDrawerIncompleteSlot
                : l10n.createDrawerIncompleteSlots(count.toString()),
            style: style,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomButton(BuildContext context) {
    const buttonHeight = 48.0;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return ValueListenableBuilder<CreateDrawerState>(
          valueListenable: drawerState,
          builder: (context, state, __) {
          final n = controller.slotCount;
          final label = n > 1
              ? AppLocalizations.of(context)!.createCardsButton
              : AppLocalizations.of(context)!.createCardButton;
          final enabled =
              state.canCreate && !controller.isCreatingConcept && state.isOnline;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          const shape = RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10)),
          );
          const progressChild = SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          );
          final labelChild = Text(
            label,
            style: TextStyle(
              fontSize: AppTypography.scaleFontSize(16),
              fontWeight: FontWeight.w600,
            ),
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: SizedBox(
              width: double.infinity,
              height: buttonHeight,
              child: isDark
                  ? FilledButton(
                      onPressed: enabled ? onCreate : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, buttonHeight),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
                        shape: shape,
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      ),
                      child: controller.isCreatingConcept ? progressChild : labelChild,
                    )
                  : ElevatedButton(
                      onPressed: enabled ? onCreate : null,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, buttonHeight),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 0),
                        shape: shape,
                      ),
                      child: controller.isCreatingConcept ? progressChild : labelChild,
                    ),
            ),
          );
          },
        );
      },
    );
  }

  Widget _buildOfflineMessage(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.wifi_off_rounded,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            l10n.offlineReconnectToContinue,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
      ],
    );
  }
}

/// Shows the create drawer as a bottom sheet (same pattern as topic drawer, leaderboard drawer).
/// [drawerState] is updated by the caller when slot count, images or captions change.
void showCreateDrawer(
  BuildContext context, {
  required CreateConceptController controller,
  required ValueListenable<CreateDrawerState> drawerState,
  required VoidCallback onCreate,
  required VoidCallback onClose,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: true,
    enableDrag: true,
    builder: (context) => DraggableSheetWrapper(
      initialChildSize: 0.5,
      minChildSize: 0.25,
      maxChildSize: 0.9,
      childBuilder: (scrollController) => CreateDrawer(
        controller: controller,
        drawerState: drawerState,
        onCreate: onCreate,
        onClose: onClose,
        scrollController: scrollController,
      ),
    ),
  );
}
