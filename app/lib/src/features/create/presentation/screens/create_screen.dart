import 'package:flutter/material.dart';
import '../widgets/create_concept_section.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';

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
                  const ScreenHeader(
                    title: 'Create Flashcards',
                    description: 'Generate new flashcards by creating concepts with lemmas and phrases. Add images and audio to enhance your learning experience.',
                    icon: Icons.create_rounded,
                  ),
                  const SizedBox(height: 24),
                  // Create Concepts
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: isWideScreen ? 16.0 : 16.0,
                    ),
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

