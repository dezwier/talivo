import 'package:flutter/foundation.dart';

import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_topic.dart';

/// How much reviewing a rule needs, as the catalog judged it ([CourseStep.repetition]).
enum RuleType {
  /// A core rule to apply without thinking: it takes practice.
  drill,

  /// One card is enough to know it.
  once;

  /// Null for a rule not judged (yet).
  static RuleType? of(CourseStep step) => switch (step.repetition) {
        'drill' => drill,
        'once' => once,
        _ => null,
      };
}

/// Which rule cards a screen shows (the Cards grid) or asks (the Course lessons): those whose
/// title holds [query], of a subject and a type that are on. Every subject and type is on until
/// one is turned off, so a subject the course adds later shows too. Kept while the app runs.
class RulesFilter extends ChangeNotifier {
  String _query = '';
  Set<TheoryCardTopic> _subjectsOff = const {};
  Set<RuleType> _typesOff = const {};

  /// What the title must hold, as typed.
  String get query => _query;
  Set<TheoryCardTopic> get subjectsOff => _subjectsOff;
  Set<RuleType> get typesOff => _typesOff;

  /// A search, a subject or a type narrows the cards: the filter button shows its dot.
  bool get isActive => _query.trim().isNotEmpty || _subjectsOff.isNotEmpty || _typesOff.isNotEmpty;

  set query(String value) {
    if (value == _query) return;
    _query = value;
    notifyListeners();
  }

  set subjectsOff(Set<TheoryCardTopic> value) {
    if (setEquals(value, _subjectsOff)) return;
    _subjectsOff = Set.unmodifiable(value);
    notifyListeners();
  }

  set typesOff(Set<RuleType> value) {
    if (setEquals(value, _typesOff)) return;
    _typesOff = Set.unmodifiable(value);
    notifyListeners();
  }

  /// [step] passes the search, its subject is on and so is its type. A rule without a type shows
  /// while every type is on.
  bool matches(CourseStep step) {
    final words = _query.trim().toLowerCase();
    if (words.isNotEmpty && !step.title.toLowerCase().contains(words)) return false;
    if (_subjectsOff.contains(TheoryCardTopic.of(step.category))) return false;
    if (_typesOff.isEmpty) return true;
    final type = RuleType.of(step);
    return type != null && !_typesOff.contains(type);
  }

  /// The subjects of [steps], in the order they first come.
  static List<TheoryCardTopic> subjectsOf(Iterable<CourseStep> steps) {
    final subjects = <TheoryCardTopic>{};
    for (final step in steps) {
      subjects.add(TheoryCardTopic.of(step.category));
    }
    return subjects.toList();
  }
}
