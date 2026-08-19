import 'package:flutter/material.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_concept_section.dart';
import 'package:archipelago/src/common_widgets/screen_header.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class GenerateFlashcardsScreen extends StatefulWidget {
  final bool isCurrentTab;
  final bool asRoute;
  final void Function()? onNavigateToProfile;
  final void Function()? onNavigateToCards;

  const GenerateFlashcardsScreen({
    super.key,
    this.isCurrentTab = true,
    this.asRoute = false,
    this.onNavigateToProfile,
    this.onNavigateToCards,
  });

  static Future<void> openAsRoute(
    BuildContext context, {
    void Function()? onNavigateToProfile,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (routeContext) => GenerateFlashcardsScreen(
          asRoute: true,
          onNavigateToProfile: onNavigateToProfile,
          onNavigateToCards: () {
            Navigator.of(routeContext).pop();
          },
        ),
      ),
    );
  }

  @override
  State<GenerateFlashcardsScreen> createState() => _GenerateFlashcardsScreenState();
}

class _GenerateFlashcardsScreenState extends State<GenerateFlashcardsScreen> {

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: widget.asRoute
          ? AppBar(
              title: Text(l10n.createScreenTitle),
            )
          : null,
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
                  if (!widget.asRoute)
                    ScreenHeader(
                      title: l10n.createScreenTitle,
                      description: l10n.createScreenDescription,
                      icon: Icons.edit_outlined,
                    ),
                  SizedBox(height: widget.asRoute ? 8 : 16),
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
