import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_deck_chips_row.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// Topic deck picker for the create flow: header, a leading "New Deck" tile,
/// one row by default, two rows when there are 4+ decks.
class CreateTopicChipsRow extends StatelessWidget {
  final List<Topic> topics;
  final Set<int> selectedTopicIds;
  final bool isLoading;
  final bool enabled;
  final ValueChanged<Topic> onTopicPressed;
  final ValueChanged<Topic>? onTopicLongPressed;
  final VoidCallback onAddTopicPressed;
  final VoidCallback onManagePressed;

  const CreateTopicChipsRow({
    super.key,
    required this.topics,
    required this.selectedTopicIds,
    required this.isLoading,
    required this.enabled,
    required this.onTopicPressed,
    this.onTopicLongPressed,
    required this.onAddTopicPressed,
    required this.onManagePressed,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TopicDeckChipsRow(
      topics: topics,
      selectedTopicIds: selectedTopicIds,
      isLoading: isLoading,
      enabled: enabled,
      leadingBuilder: (width, height) => TopicDeckNewTile(
        label: l10n.createNewDeck,
        enabled: enabled,
        width: width,
        height: height,
        onPressed: onAddTopicPressed,
      ),
      onTopicPressed: onTopicPressed,
      onTopicLongPressed: onTopicLongPressed,
      onManagePressed: onManagePressed,
    );
  }
}
