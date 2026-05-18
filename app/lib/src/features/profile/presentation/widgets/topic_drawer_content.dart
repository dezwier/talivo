import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/dictionary/domain/concept_edit_permission.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/dictionary_card_remote_actions.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_card_layout.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/drawers/report_content_drawer.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_long_press.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';
import 'package:archipelago/src/common_widgets/offline_state_widgets.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:provider/provider.dart';

/// Shared content section for drawers that show dictionary cards.
class DictionaryItemsDrawerContent extends StatelessWidget {
  final bool isLoading;
  final String? errorMessage;
  final List<PairedDictionaryItem> items;
  final bool hasNextPage;
  final bool isLoadingMore;
  final Map<String, bool> languageVisibility;
  final List<String> languagesToShow;
  final ScrollController? scrollController;
  final User currentUser;
  final VoidCallback onRetry;
  final VoidCallback onLoadMore;
  final void Function(PairedDictionaryItem item, void Function()? onEditDoneWithoutRegen) onEdit;
  final void Function(PairedDictionaryItem item) onDelete;
  final void Function(PairedDictionaryItem item) onItemUpdated;
  /// User may edit cards in this topic (owner or shared recipient).
  final bool canEditCardsInTopic;
  /// Pending share request: show accept/decline at the top of the content (below header).
  final bool showShareRequestActions;
  final bool shareRequestIsCoOwner;
  final bool isHandlingShareRequest;
  final VoidCallback? onAcceptShareRequest;
  final VoidCallback? onDeclineShareRequest;

  /// Refetch topic list after grammar breakdown / concept refresh (same as Cards tab).
  final Future<void> Function(int conceptId)? onRefreshConcept;

  /// When non-null, missing lemmas show generate (same as dictionary hub).
  final Future<void> Function(int conceptId, String languageCode)?
      onGenerateMissingLemma;

  /// When non-null, replaces the default topic-drawer empty copy (e.g. Leitner bin drawer).
  final String? emptyTitle;
  final String? emptyHint;

  const DictionaryItemsDrawerContent({
    super.key,
    required this.isLoading,
    required this.errorMessage,
    required this.items,
    required this.hasNextPage,
    required this.isLoadingMore,
    required this.languageVisibility,
    required this.languagesToShow,
    this.scrollController,
    required this.currentUser,
    required this.onRetry,
    required this.onLoadMore,
    required this.onEdit,
    required this.onDelete,
    required this.onItemUpdated,
    required this.canEditCardsInTopic,
    this.showShareRequestActions = false,
    this.shareRequestIsCoOwner = false,
    this.isHandlingShareRequest = false,
    this.onAcceptShareRequest,
    this.onDeclineShareRequest,
    this.onRefreshConcept,
    this.onGenerateMissingLemma,
    this.emptyTitle,
    this.emptyHint,
  });

  @override
  Widget build(BuildContext context) {
    Widget main;
    if (isLoading && items.isEmpty) {
      main = const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    } else if (errorMessage != null && items.isEmpty) {
      main = Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: OfflinePlaceholderCard(
            title: AppLocalizations.of(context)!.offlinePlaceholderTitle,
            message: errorMessage!,
            onRetry: onRetry,
            retryLabel: AppLocalizations.of(context)!.commonRetry,
          ),
        ),
      );
    } else if (items.isEmpty) {
      main = Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.inbox_outlined,
                size: 48,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.3),
              ),
              const SizedBox(height: 16),
              Text(
                emptyTitle ?? AppLocalizations.of(context)!.topicsNoItemsInTopic,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                emptyHint ??
                    AppLocalizations.of(context)!.topicsAddPhrasesToTopicHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.6),
                    ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    } else {
      main = ListView.builder(
      controller: scrollController,
      // Horizontal inset is on [DictionaryItemWidget]. Top inset on the list.
      padding: kDictionaryCardListTopPadding,
      itemCount: items.length + (hasNextPage ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == items.length) {
          if (isLoadingMore) {
            return const Padding(
              padding: EdgeInsets.all(16.0),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            );
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            onLoadMore();
          });
          return const SizedBox.shrink();
        }

        final item = items[index];
        final l10n = AppLocalizations.of(context)!;
        final languages = Provider.of<LanguagesProvider>(context, listen: false)
            .languages;
        final languagesWithGender = languages
            .where((l) => l.hasGender)
            .map((l) => l.code.toLowerCase())
            .toSet();
        final languagesWithMultipleArticles = languages
            .where((l) => l.hasMultipleArticles)
            .map((l) => l.code.toLowerCase())
            .toSet();
        final learnAvail = learnCardAvailability(
          item: item,
          currentUserId: currentUser.id,
          learningLanguageCode: currentUser.langLearning,
        );
        final topicsForEdit = canEditCardsInTopic
            ? Provider.of<TopicsProvider>(context, listen: false).topics
            : const <Topic>[];
        final editEnabled = canEditCardsInTopic &&
            userCanEditConcept(
              item,
              currentUser.id,
              topicsForEdit,
              isAdmin: currentUser.isAdmin,
            );
        final reportEnabled = !showShareRequestActions;
        return DictionaryItemWidget(
          item: item,
          sourceLanguageCode: currentUser.langNative,
          targetLanguageCode: currentUser.langLearning,
          languagesWithGender: languagesWithGender,
          languagesWithMultipleArticles: languagesWithMultipleArticles,
          languageVisibility: languageVisibility,
          languagesToShow: languagesToShow,
          showDescription: true,
          showExtraInfo: true,
          showImage: true,
          showConceptInfo: true,
          showTopicIconsInCenteredMetadata: true,
          showActionButtons: true,
          allItems: items,
          onTap: null,
          showLongPressActions: true,
          editEnabled: editEnabled,
          editDisabledMessage: editEnabled
              ? ''
              : l10n.dictionaryLongPressEditDisabled,
          onEditPressed: () => onEdit(item, null),
          learnEnabled: true,
          learnDisabledMessage: learnCardDisabledMessage(l10n, learnAvail),
          onLearnPressed: () => SingleConceptLessonNotifier().request(
                item.conceptId,
                context: context,
              ),
          onLearnBlockedMessage: () => learnBlockedMessageForNewCard(
            context: context,
            user: currentUser,
            learningLanguageCode: currentUser.langLearning ?? '',
            conceptId: item.conceptId,
          ),
          reportEnabled: reportEnabled,
          reportDisabledMessage: reportEnabled
              ? l10n.dictionaryLongPressReportDisabled
              : '',
          onReportPressed: () => showReportContentDrawer(context, item: item),
          onDelete: () => onDelete(item),
          onItemUpdated: onItemUpdated,
          onGenerateMissingLemma: onGenerateMissingLemma,
          currentUserId: currentUser.id,
          useHubScrollableFaces: true,
          hubSnapCardHeight: false,
          flashcardFacePair: DictionaryFlashcardFacePair.learning,
          onRefreshConcept: onRefreshConcept,
        );
      },
    );
    }

    if (!showShareRequestActions) {
      return main;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: isHandlingShareRequest ? null : onAcceptShareRequest,
                      child: const Text('Accept'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isHandlingShareRequest ? null : onDeclineShareRequest,
                      child: const Text('Decline'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'If you accept, these cards will be added to your cards and be available for learning. '
                'You will also ${shareRequestIsCoOwner ? 'be' : 'not be'} able to add, edit and delete cards, or edit the topic deck.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
              ),
            ],
          ),
        ),
        Expanded(child: main),
      ],
    );
  }
}

typedef TopicDrawerContent = DictionaryItemsDrawerContent;
