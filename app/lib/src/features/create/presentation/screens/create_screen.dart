import 'package:flutter/material.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_concept_section.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class GenerateFlashcardsScreen extends StatefulWidget {
  final bool isCurrentTab;
  final void Function()? onNavigateToProfile;
  final void Function()? onNavigateToCards;

  const GenerateFlashcardsScreen({
    super.key,
    this.isCurrentTab = true,
    this.onNavigateToProfile,
    this.onNavigateToCards,
  });

  @override
  State<GenerateFlashcardsScreen> createState() => _GenerateFlashcardsScreenState();
}

class _GenerateFlashcardsScreenState extends State<GenerateFlashcardsScreen> {

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: () {
          FocusScope.of(context).unfocus();
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ScreenHeader(
                    title: AppLocalizations.of(context)!.createScreenTitle,
                    description: AppLocalizations.of(context)!.createScreenDescription,
                    icon: Icons.edit_outlined,
                  ),
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: CreateConceptSection(
                      onNavigateToProfile: widget.onNavigateToProfile,
                      onNavigateToCards: widget.onNavigateToCards,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

