import 'package:flutter/material.dart';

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

/// A square's label: the card's title, or its name's last part while the card is not made yet
/// (`definite_il` → `definite il`).
String courseStepLabel(String title, String name) {
  final text = title.trim();
  if (text.isNotEmpty) return text;
  final last = name.split('.').last.replaceAll('_', ' ').trim();
  return last;
}
