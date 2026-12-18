import 'package:flutter/material.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_concept_section.dart';

class GenerateFlashcardsScreen extends StatelessWidget {
  final void Function()? onNavigateToProfile;
  final void Function()? onNavigateToCards;
  final VoidCallback? onDismiss;

  const GenerateFlashcardsScreen({
    super.key,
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
