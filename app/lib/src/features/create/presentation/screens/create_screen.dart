import 'package:flutter/material.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_concept_section.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

class GenerateFlashcardsScreen extends StatelessWidget {
  /// The subject it was opened from.
  final CardKind kind;
  final void Function()? onNavigateToProfile;
  final void Function()? onNavigateToCards;
  final VoidCallback? onDismiss;

  const GenerateFlashcardsScreen({
    super.key,
    required this.kind,
    this.onNavigateToProfile,
    this.onNavigateToCards,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: GestureDetector(
        onTap: () {
          FocusScope.of(context).unfocus();
        },
        child: SizedBox.expand(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: CreateConceptSection(
                    kind: kind,
                    onNavigateToProfile: onNavigateToProfile,
                    onNavigateToCards: onNavigateToCards,
                    onDismiss: onDismiss,
                  ),
                ),
                // Past the end, room for Apple's floating tab bar.
                SizedBox(height: 8 + MediaQuery.paddingOf(context).bottom),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
