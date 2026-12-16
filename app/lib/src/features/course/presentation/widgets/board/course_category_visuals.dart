import 'package:flutter/material.dart';

import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

/// The icon of a card's category (the first part of its name: `morphology`, `syntax`, ...).
IconData courseCategoryIcon(String category) {
  final normalized = category.trim().toLowerCase().replaceAll(RegExp(r'[-_\s]+'), '_');
  switch (normalized) {
    case 'introduction':
      return Icons.wb_sunny_rounded;
    case 'phonology':
      return Icons.graphic_eq_rounded;
    case 'orthography':
      return Icons.spellcheck_rounded;
    case 'morphology':
      return Icons.extension_rounded;
    case 'syntax':
      return Icons.account_tree_rounded;
    case 'lexicon_semantics':
      return Icons.menu_book_rounded;
    case 'pragmatics':
      return Icons.chat_bubble_rounded;
    case 'discourse':
      return Icons.forum_rounded;
    default:
      return Icons.book_rounded;
  }
}

/// A card's label in a stop's list: its title, or its name's last part while the card is not made yet
/// (`definite_il` → `definite il`).
String courseStepLabel(String title, String name) {
  final text = title.trim();
  if (text.isNotEmpty) return text;
  final last = name.split('.').last.replaceAll('_', ' ').trim();
  return last;
}

/// A stop's icon: its category's, or the shuffle of a practice.
IconData courseStopIcon(CourseStop stop) => stop.isPractice ? Icons.shuffle_rounded : courseCategoryIcon(stop.category);

/// A stop's name: its category's topic label ("Sounds"), numbered when the category is split
/// ("Forms 2"); "Practice" for a practice stop.
String courseStopLabel(CourseStop stop, AppLocalizations l10n) {
  if (stop.isPractice) return l10n.coursePracticeStop;
  final topic = TheoryCardTopic.of(stop.category).label(l10n);
  return stop.part > 0 ? l10n.courseStopPart(topic, stop.part) : topic;
}
