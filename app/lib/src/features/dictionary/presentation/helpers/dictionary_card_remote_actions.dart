import 'package:flutter/material.dart';
import 'package:archipelago/src/features/learn/data/learn_service.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';

/// Checks whether the learn action should be blocked with a user-visible message.
Future<String?> learnBlockedMessageForNewCard({
  required BuildContext context,
  required User user,
  required String learningLanguageCode,
  required int conceptId,
}) async {
  final learningCode = learningLanguageCode.trim().toLowerCase();
  if (learningCode.isEmpty) return null;

  final result = await LearnService.getNewCards(
    userId: user.id,
    language: learningCode,
    nativeLanguage: user.langNative,
    maxN: 1,
    includeWithUserLemma: false,
    includeWithoutUserLemma: true,
    cardMode: 'new',
    conceptId: conceptId,
    learningScriptCodes: null,
  );
  if (!context.mounted) return null;

  if (result['success'] != true) {
    return result['message'] as String? ?? 'Could not check learning status';
  }

  final concepts = result['concepts'] as List<dynamic>? ?? const [];
  if (concepts.isNotEmpty) {
    return null;
  }

  var hasMultipleScripts = false;
  try {
    final scripts = await LearnService.getLanguageScripts(
      languageCode: learningCode,
    );
    hasMultipleScripts = scripts.length >= 2;
  } catch (_) {}
  return hasMultipleScripts
      ? 'You are already learning this card (all scripts).'
      : 'You are already learning this card.';
}
