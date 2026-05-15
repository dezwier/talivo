import 'package:flutter/material.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';

enum DictionaryItemEvaluationLayout { sideBySide, stacked }

typedef DictionaryItemLemmaTitleOverrideBuilder = Widget Function(
  BuildContext context,
  DictionaryCard card,
  String languageCode,
);

class DictionaryItemEvaluationData {
  final String languageCode;
  final bool isSuccess;
  final bool isNeutral;
  final String enteredText;
  final String correctText;
  final DictionaryItemEvaluationLayout layout;
  final String? scriptHint;

  const DictionaryItemEvaluationData({
    required this.languageCode,
    required this.isSuccess,
    this.isNeutral = false,
    required this.enteredText,
    required this.correctText,
    required this.layout,
    this.scriptHint,
  });
}
