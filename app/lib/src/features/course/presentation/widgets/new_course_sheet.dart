import 'package:flutter/material.dart';

import 'package:archipelago/src/common_widgets/sheet_handle.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The message that a new version of the course of [language] is ready, and what starting it
/// costs. True when the learner wants to start it now.
Future<bool> showNewCourseSheet(BuildContext context, {required String language}) async {
  final wanted = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => NewCourseSheet(language: language),
  );
  return wanted ?? false;
}

class NewCourseSheet extends StatelessWidget {
  const NewCourseSheet({super.key, required this.language});

  /// The learning language's name.
  final String language;

  static const startKey = 'new-course-start';
  static const laterKey = 'new-course-later';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dark ? AppColors.darkBackground : AppColors.lightBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Center(child: SheetHandle()),
              const SizedBox(height: 20),
              Icon(Icons.auto_awesome_rounded, size: 56, color: theme.colorScheme.primary),
              const SizedBox(height: 12),
              Text(
                l10n.newCourseTitle(language),
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Text(
                '${l10n.newCourseBody} ${l10n.newCourseLaterHint}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge?.copyWith(height: 1.45),
              ),
              const SizedBox(height: 24),
              FilledButton(
                key: const ValueKey<String>(startKey),
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(l10n.newCourseStart),
              ),
              TextButton(
                key: const ValueKey<String>(laterKey),
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.newCourseLater),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
