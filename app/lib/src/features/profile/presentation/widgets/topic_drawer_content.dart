import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/dictionary/domain/concept_edit_permission.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_long_press.dart';
import 'package:archipelago/src/features/learn/presentation/controllers/single_concept_lesson_notifier.dart';

/// Content section of the topic drawer: loading, error, empty, or list of dictionary items with load-more.
class TopicDrawerContent extends StatelessWidget {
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

  const TopicDrawerContent({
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
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading && items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32.0),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (errorMessage != null && items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                AppLocalizations.of(context)!.topicsErrorLoadingItems,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                errorMessage!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: onRetry,
                child: Text(AppLocalizations.of(context)!.commonRetry),
              ),
            ],
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return Center(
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
                AppLocalizations.of(context)!.topicsNoItemsInTopic,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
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
    }

    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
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
        final learnAvail = learnCardAvailability(
          item: item,
          currentUserId: currentUser.id,
          learningLanguageCode: currentUser.langLearning,
        );
        final learnEnabled = learnAvail == LearnCardAvailability.available;
        return DictionaryItemWidget(
          item: item,
          sourceLanguageCode: currentUser.langNative,
          targetLanguageCode: currentUser.langLearning,
          languageVisibility: languageVisibility,
          languagesToShow: languagesToShow,
          showDescription: true,
          showExtraInfo: true,
          showImage: true,
          showConceptInfo: true,
          showActionButtons: true,
          allItems: items,
          onTap: null,
          showLongPressActions: true,
          editEnabled: canEditCardsInTopic,
          editDisabledMessage: canEditCardsInTopic
              ? ''
              : l10n.dictionaryLongPressEditDisabled,
          onEditPressed: () => onEdit(item, null),
          learnEnabled: learnEnabled,
          learnDisabledMessage: learnCardDisabledMessage(l10n, learnAvail),
          onLearnPressed: () =>
              SingleConceptLessonNotifier().request(item.conceptId),
          reportEnabled: false,
          reportDisabledMessage: '',
          onReportPressed: () {},
          onDelete: () => onDelete(item),
          onItemUpdated: onItemUpdated,
          currentUserId: currentUser.id,
        );
      },
    );
  }
}
