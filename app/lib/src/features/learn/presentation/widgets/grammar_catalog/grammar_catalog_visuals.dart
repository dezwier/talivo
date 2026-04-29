import 'package:flutter/material.dart';

String _normalizeCategoryLabel(String value) {
  final normalized = value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[-_]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ');

  switch (normalized) {
    case 'orto':
    case 'ortography':
      return 'orthography';
    case 'morfology':
      return 'morphology';
    case 'lexonsementix':
    case 'lex sem':
    case 'lexsem':
    case 'lexicon semantix':
    case 'lexicon sementics':
    case 'lexicon semantics':
      return 'lexicon semantics';
    case 'phono':
      return 'phonology';
    case 'morpho':
      return 'morphology';
    default:
      return normalized;
  }
}

String grammarCatalogCategoryFromFeatureName(String featureName) {
  final parts = featureName.split('.');
  final category = parts.isNotEmpty ? parts.first : featureName;
  final raw = category.replaceAll('_', ' ');
  return grammarCatalogToTitleCase(raw);
}

String grammarCatalogToTitleCase(String input) {
  final normalized = input.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (normalized.isEmpty) return normalized;
  return normalized
      .split(' ')
      .map((word) {
        if (word.isEmpty) return word;
        if (word.length <= 2) return word.toUpperCase();
        final lower = word.toLowerCase();
        return '${lower[0].toUpperCase()}${lower.substring(1)}';
      })
      .join(' ');
}

int grammarCatalogStableHash(String value) {
  var hash = 0;
  for (final codeUnit in value.codeUnits) {
    hash = (hash * 31 + codeUnit) & 0x7fffffff;
  }
  return hash;
}

IconData grammarCatalogCategoryIcon(String categoryLabel) {
  if (categoryLabel.trim().isEmpty) return Icons.book_rounded;

  final normalized = _normalizeCategoryLabel(categoryLabel);
  switch (normalized) {
    case 'introduction':
      return Icons.wb_sunny_rounded;
    case 'phonology':
      return Icons.hearing_rounded;
    case 'lexicon semantics':
      return Icons.library_books_rounded;
    case 'pragmatics':
      return Icons.chat_bubble_rounded;
    default:
      break;
  }

  const icons = <IconData>[
    Icons.translate_rounded,
    Icons.rule_rounded,
    Icons.format_list_bulleted_rounded,
    Icons.g_translate_rounded,
    Icons.spellcheck_rounded,
    Icons.subtitles_rounded,
    Icons.filter_alt_rounded,
    Icons.format_quote_rounded,
    Icons.auto_awesome_rounded,
    Icons.change_history_rounded,
    Icons.tonality_rounded,
    Icons.grid_view_rounded,
  ];
  final idx = grammarCatalogStableHash(normalized) % icons.length;
  return icons[idx];
}

Color grammarCatalogCefrPastelBg(String cefr, ColorScheme colorScheme) {
  final normalized = cefr.trim().toUpperCase();
  final isDarkTheme = colorScheme.brightness == Brightness.dark;
  switch (normalized) {
    case 'A1':
      return isDarkTheme
          ? const Color(0xFF81C784)
          : const Color(0xFFC8E6C9);
    case 'A2':
      return isDarkTheme
          ? const Color(0xFF66BB6A)
          : const Color(0xFFA5D6A7);
    case 'B1':
      return isDarkTheme
          ? const Color(0xFF64B5F6)
          : const Color(0xFFBBDEFB);
    case 'B2':
      return isDarkTheme
          ? const Color(0xFF42A5F5)
          : const Color(0xFF90CAF9);
    case 'C1':
      return isDarkTheme
          ? const Color(0xFFFFD54F)
          : const Color(0xFFFFECB3);
    case 'C2':
      return isDarkTheme
          ? const Color(0xFFFFCA28)
          : const Color(0xFFFFE082);
    default:
      return colorScheme.surfaceContainerHighest;
  }
}

Color grammarCatalogCategoryPastelBg(
  String categoryLabel,
  ColorScheme colorScheme,
) {
  final normalized = _normalizeCategoryLabel(categoryLabel);
  if (normalized.isEmpty) return colorScheme.surfaceContainerHighest;
  final isDarkTheme = colorScheme.brightness == Brightness.dark;
  switch (normalized) {
    case 'introduction':
      return isDarkTheme
          ? const Color(0xFFFFCA28)
          : const Color(0xFFFFE7A0);
    case 'phonology':
    case 'orthography':
      return isDarkTheme
          ? const Color(0xFF66BB6A)
          : const Color(0xFFB7DCB8);
    case 'morphology':
    case 'syntax':
    case 'lexicon semantics':
      return isDarkTheme
          ? const Color(0xFF42A5F5)
          : const Color(0xFFA8CFF3);
    case 'pragmatics':
    case 'discourse':
      return isDarkTheme
          ? const Color(0xFFFFCA28)
          : const Color(0xFFFFE7A0);
    default:
      return colorScheme.surfaceContainerHighest;
  }
}

IconData grammarCatalogCefrIcon(String cefr) {
  final normalized = cefr.trim().toUpperCase();
  if (normalized.startsWith('A')) return Icons.emoji_objects_rounded;
  if (normalized.startsWith('B')) return Icons.menu_book_rounded;
  if (normalized.startsWith('C')) return Icons.workspace_premium_rounded;
  return Icons.school_rounded;
}

String grammarCatalogCefrShortExplanation(String cefr) {
  switch (cefr.trim().toUpperCase()) {
    case 'A1':
      return 'Around 500 words and very basic grammar for simple phrases and questions.';
    case 'A2':
      return 'Around 1,000 words and core grammar for daily routines and short conversations.';
    case 'B1':
      return 'Around 2,000 words and connected grammar for opinions, past events, and plans.';
    case 'B2':
      return 'Around 4,000 words and stronger grammar for nuanced discussion and longer texts.';
    case 'C1':
      return 'Around 8,000 words and advanced grammar for precise, flexible communication.';
    case 'C2':
      return '10,000+ words and near-native grammar control across formal and informal contexts.';
    default:
      return 'Vocabulary and grammar depth scale with the CEFR level.';
  }
}

String grammarCatalogCategoryShortExplanation(String categoryLabel) {
  final normalized = _normalizeCategoryLabel(categoryLabel);
  switch (normalized) {
    case 'introduction':
      return 'Foundational basics: script, categories, and first concepts to get started.';
    case 'phonology':
      return 'Sound patterns: pronunciation, stress, rhythm, and intonation.';
    case 'orthography':
      return 'Writing system rules: spelling, letters, punctuation, and capitalization.';
    case 'morphology':
      return 'Word structure: roots, affixes, inflection, and word formation.';
    case 'syntax':
      return 'Sentence structure: word order, agreement, and clause patterns.';
    case 'lexicon semantics':
      return 'Vocabulary and meaning: word choice, senses, and semantic relations.';
    case 'pragmatics':
      return 'Language in context: implied meaning, tone, politeness, and intent.';
    case 'discourse':
      return 'Connected communication: coherence, cohesion, and text-level structure.';
    default:
      return 'Related grammar topics grouped by linguistic domain.';
  }
}

Color grammarCatalogOnPastelBg(Color bg, ColorScheme colorScheme) {
  return bg.computeLuminance() < 0.4 ? Colors.white : colorScheme.onSurface;
}
