import 'package:flutter/material.dart';
import '../widgets/create_concept_section.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class GenerateFlashcardsScreen extends StatefulWidget {
  const GenerateFlashcardsScreen({
    super.key,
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
            final isWideScreen = constraints.maxWidth >= 1024;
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
                  // Create Concepts
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.0),
                    child: const CreateConceptSection(),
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

