import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/hub_greeting.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/utils/language_display_name.dart';

/// Cards-style greeting for the Course tab.
class CourseGreeting extends StatelessWidget {
  const CourseGreeting({
    super.key,
    this.now,
    this.languageNameOverride,
    this.languageCodeOverride,
  });

  final DateTime? now;
  final String? languageNameOverride;
  final String? languageCodeOverride;

  @override
  Widget build(BuildContext context) {
    return HubGreeting(
      now: now,
      languageName: languageNameOverride ?? _learningLanguageName(context),
      languageCode: languageCodeOverride ?? _learningLanguageCode(context),
      prominent: true,
    );
  }

  String? _learningLanguageCode(BuildContext context) {
    if (languageCodeOverride != null) return languageCodeOverride;
    try {
      final code =
          context.watch<AuthProvider>().currentUser?.langLearning?.trim();
      if (code == null || code.isEmpty) return null;
      return code.toLowerCase();
    } catch (_) {
      return null;
    }
  }

  String? _learningLanguageName(BuildContext context) {
    final code = _learningLanguageCode(context);
    if (code == null) return null;
    LanguagesProvider? languages;
    try {
      languages = context.watch<LanguagesProvider>();
    } catch (_) {
      languages = null;
    }
    Language? match;
    for (final language in languages?.languages ?? const <Language>[]) {
      if (language.code == code) {
        match = language;
        break;
      }
    }
    match ??= Language(
      code: code,
      name: code,
      hasGender: false,
      hasMultipleArticles: false,
    );
    return getLanguageDisplayName(context, match);
  }
}
