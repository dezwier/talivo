import 'package:flutter/material.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';

/// Small-print message: "This card will be created in X. Update your languages in Profile > Settings."
/// Used in the create drawer and optionally elsewhere.
class CreateLanguagesMessage extends StatelessWidget {
  final CreateConceptController controller;

  const CreateLanguagesMessage({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final user = controller.currentUser;
    if (user == null || controller.selectedLanguages.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final style = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.8),
    );
    final prefix = controller.slotCount >= 2
        ? l10n.createCardsCreatedInPrefix
        : l10n.createCardCreatedInPrefix;
    final suffix = l10n.createCardCreatedInSuffix;
    final codes = controller.selectedLanguages;
    final children = <Widget>[
      Text(prefix, style: style),
    ];
    for (var i = 0; i < codes.length; i++) {
      final code = codes.elementAt(i);
      String name = code;
      for (final lang in controller.languages) {
        if (lang.code == code) {
          name = lang.name;
          break;
        }
      }
      final isLast = i == codes.length - 1;
      children.add(LanguageFlagWidget(languageCode: code, size: 14));
      children.add(const SizedBox(width: 4));
      children.add(Text(isLast ? '$name.' : name, style: style));
      if (!isLast) {
        children.add(Text(' ${l10n.createCardCreatedInConnector} ', style: style));
      }
    }
    children.add(Text(suffix, style: style));
    return Padding(
      padding: const EdgeInsets.only(top: 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline,
            size: 16,
            color: Theme.of(context)
                .colorScheme
                .onSurface
                .withValues(alpha: 0.8),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
